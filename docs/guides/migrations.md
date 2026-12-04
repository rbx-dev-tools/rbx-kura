# Migrations: changing your data over time

Your game changes after release. Say the first build saved each player's inventory with a field `gold`. In the next build you call it `coins`, and your code reads `data.coins`. But every player who played the first build still has `gold` in their saved data: without help, they would load with no coins at all.

A **migration step** fixes that. It is a small function you write once, which turns the data as the old build saved it into the data as the new build reads it. The library runs it for each player, on their first load with the new build, and saves the result.

## What changes in the saved record

Here is the saved record of a player before and after the new build loads them, shown as JSON (the other fields of `meta`, such as the session lock, are left out):

=== "Stored before"

    ```json
    {
      "data": { "inventory": { "gold": 7, "items": ["sword"] } },
      "meta": {}
    }
    ```

=== "Stored after"

    ```json
    {
      "data": { "inventory": { "coins": 7, "items": ["sword"] } },
      "meta": { "versions": { "inventory": 1 } }
    }
    ```

**Where the version lives:** one number per slice, in `meta.versions`. It counts how many steps of that slice the saved data has been through. Nothing is added inside the slice's own data, and a slice with no migration has no number at all (absent means 0). Here `inventory` went from 0 (absent) to 1, because the new build has one step for it.

When a player loads, the library compares that number with the steps the build declares, runs the steps above it, in order, then saves the result with the new number. So:

- **each step runs once per player**, at their first load with the build that added it, on whichever server that is;
- a player who skipped several updates runs every step they missed, in order;
- **a new player runs no step**: they start from the `default`, which is already in the newest shape.

The steps run on a copy, before the player is loaded. If one fails (it raises, or a check refuses its result), the load is refused with `MigrationFailed`, nothing is written, and the saved data stays as it was: fix the step and publish again. The player sees your `loadFailed` message, and the output says which step failed:

```lua
-- What the load answers:
{ ok = false, reason = "MigrationFailed" }
-- What the output shows, with the stack:
-- [kura] LoadFailed mygame/u1234567890: the load is refused (MigrationFailed): slice "inventory"
-- step 1 ("goldIsCoins"): Inventory:12: attempt to perform arithmetic (add) on nil and number
```

## Adding a field

Loading needs nothing: add the field to the `default`, and every player saved before gets it at their next load. **Your operations must keep the fields they receive.** An operation that builds a new table, such as `return { balance = data.balance + amount }, nil`, drops `level`, and the call answers `Invalid`:

```text
Coins.earn returned a table without level: change the table you received and return it, instead of building a new one
```

Write every operation the way this one is, and a new field costs one line:

<!-- example: migrations/addField -->
```luau
type Coins = { balance: number, level: number }
local coins = store.slice<<Coins>>({
    key = "coins",
    -- `level` is new in this build. A player saved before it gets `level = 1` at their next load.
    default = { balance = 0, level = 1 },
})

local earn = coins.operation({
    name = "Coins.earn",
    run = function(data, amount: number)
        data.balance += amount -- changes what it received: `level` stays
        return data, nil
    end,
})
```

At every load, a **top-level field** of the slice that the saved data lacks gets a copy of its `default`, so a new field never reads `nil`. A field the saved data holds is never filled inside, a list (an array) is left as it is, and a field the default does not name is kept:

=== "Stored before"

    ```json
    { "data": { "coins": { "balance": 5 } } }
    ```

=== "Stored after"

    ```json
    { "data": { "coins": { "balance": 5, "level": 1 } } }
    ```

### A field inside a nested table: `reconcile`

A field added **inside** a table the record already holds, `profile.options.sfx` below, is not filled by default. Say the default went from the first form to the second, and a player was saved before:

=== "Default before"

    ```text
    { title = "", options = { music = true, volume = 1 } }
    ```

=== "Default after"

    ```text
    { title = "", options = { music = true, volume = 1, sfx = true } }
    ```

=== "Stored record"

    ```json
    { "data": { "profile": { "title": "Builder", "options": { "music": false, "volume": 0.5 } } } }
    ```

Without a fix, the load answers `{ ok = false, reason = "MissingField", detail = "profile: options.sfx is missing" }`. Nothing is written, the record is not copied to quarantine and `signals.corrupt` does not fire, since nothing is wrong with it. The output warns with the two fixes at each refusal, and in Studio and tests the same text is also raised once, so you see it before you publish. A record that also holds a wrong value is `Corrupt`.

**Fix 1:** set `reconcile = true` on the slice to fill inside nested tables too, as ProfileStore's `Reconcile`:

<!-- example: migrations/reconcileSettings -->
```luau
type Profile = { title: string, options: { music: boolean, volume: number, sfx: boolean } }
local profile = store.slice<<Profile>>({
    key = "profile",
    -- `options.sfx` is new in this build: `reconcile` fills it inside `options` too.
    default = { title = "", options = { music = true, volume = 1, sfx = true } },
    reconcile = true,
})
```

=== "Stored before"

    ```json
    { "data": { "profile": { "title": "Builder", "options": { "music": false, "volume": 0.5 } } } }
    ```

=== "Stored after"

    ```json
    { "data": { "profile": { "title": "Builder", "options": { "music": false, "volume": 0.5, "sfx": true } } } }
    ```

**Fix 2:** add a [migration step](#your-first-step) that sets the field, when the value is not simply the default or the slice must not use `reconcile`:

<!-- example: migrations/setSettingsField -->
```luau
type OldProfile = { title: string, options: { music: boolean, sfx: boolean? } }
type Profile = { title: string, options: { music: boolean, sfx: boolean } }
local profile = store.slice<<Profile>>({
    key = "profile",
    default = { title = "", options = { music = true, sfx = true } },
    migrations = {
        {
            up = function(old: OldProfile)
                old.options.sfx = true
                return old
            end,
        },
    },
})
```

**Never `reconcile` a table of owned items.** A deep fill puts back every key of the default the record lacks, so with `default = { owned = { starter = true } }` a player who sold `starter` gets it back at the next load. Without `reconcile` it stays sold:

```json
{ "data": { "shop": { "coins": 5, "owned": {} } } }
```

Keep such a table empty in the default and grant the item at the first visit (`info(id).isNew`, [A first visit](recipes.md#a-first-visit)), or put it in a slice without `reconcile`. In Studio and tests, never on a live server, a `reconcile` slice whose default holds a nested table that is not empty and holds only booleans or only numbers asks once, when it is declared, whether a player can remove items from it; for a settings table the answer is no, and nothing needs to change.

So you need a step only when the data must **change**: a field renamed, moved, split or given another type, or removed for good.

## Your first step

Describe the old format with a type of your own, as it was saved, and give it to the parameter of `up`. Then you get the fields of the old data typed: autocompletion works, and a misspelt field is a type error.

<!-- example: migrations/renameField -->
```luau
-- The format of version 0, as the previous build saved it.
type InventoryV0 = { gold: number?, items: { string } }

type Inventory = { coins: number, items: { string } }
local inventory = store.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0, items = {} },
    migrations = {
        -- 1: the field `gold` is called `coins` from this build on.
        {
            label = "goldIsCoins",
            up = function(old: InventoryV0)
                return { coins = old.gold, items = old.items }
            end,
        },
    },
})
```

`up` returns the data in the new shape. It gets a copy, so it may also change `old` in place. A player saved without `gold` gets `coins = nil` from the step, then `coins = 0` from the default. The `label` is optional: it names the step in error messages, and a move from another slice can read this slice right after it (below). Giving every step a label costs nothing.

The type of the old format is a promise you make, like the type of the slice itself: data at version 0 was written by your own code of that build, with that shape. If a player's data does not have that shape after all, the step usually raises (arithmetic on a missing number, a loop over a missing list), and the load is refused with `MigrationFailed`, writing nothing. What does not raise is caught by the slice's `validate`, which checks the final result.

Write the type once per version and keep it: it documents what the old builds saved, and the next step reads the format this one produced.

## Several steps

The next update turns the list of items into a set. Append a second step after the first one, and leave the first exactly as it was:

<!-- example: migrations/secondStep -->
```luau
-- The format of version 0, as the build before any step saved it.
type InventoryV0 = { gold: number?, items: { string } }
-- The format of version 1, as the build of step 1 saved it.
type InventoryV1 = { coins: number?, items: { string } }

-- The list is declared with its type: its steps take different types (see below).
local inventorySteps: { Kura.Migration } = {
    -- 1: the field `gold` is called `coins` from this build on.
    {
        label = "goldIsCoins",
        up = function(old: InventoryV0)
            return { coins = old.gold, items = old.items }
        end,
    },
    -- 2: the items were a list of names; they are a set, name -> true.
    {
        label = "itemsAsSet",
        up = function(old: InventoryV1)
            local set: { [string]: boolean } = {}
            for _, name in old.items do
                set[name] = true
            end
            return { coins = old.coins, items = set }
        end,
    },
}

type Inventory = { coins: number, items: { [string]: boolean } }
local inventory = store.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0, items = {} },
    migrations = inventorySteps,
})
```

A player saved before the rename runs both steps; a player saved by the previous build runs only the second.

The list is declared on its own line with its type, `{ Kura.Migration }`, because its two steps take different types. The old type solver of Luau infers a list written inline in the slice from its first entry, and would refuse the second step; the new solver accepts both forms. A list of one step, or of steps without types, can stay inline.

The library does not check that the output of step 1 matches the type step 2 expects: Luau cannot type a chain whose type changes at every step. The test of your steps (below) covers it, on real samples.

## Moving data between slices

A slice can take data from another one with a **move**: a step with `reads` and `move` instead of `up`. Here the coins leave the inventory for a new slice, the wallet. Two changes go in the same build. The inventory appends a step that drops the coins:

<!-- example: migrations/moveToWallet.drop -->
```luau
-- The format of version 2 of the inventory, as the build of its step 2 saved it.
type InventoryV2 = { coins: number?, items: { [string]: boolean } }

local inventorySteps: { Kura.Migration } = {
    -- 1 and 2: as before, unchanged.
    -- 3: the coins went to the wallet (its step 1), which read them right after step 2.
    {
        label = "coinsMoved",
        up = function(old: InventoryV2)
            return { items = old.items }
        end,
    },
}
```

And the wallet's first step reads the inventory as it stands right after its step `"itemsAsSet"`, before the coins are dropped:

<!-- example: migrations/moveToWallet.wallet -->
```luau
type Wallet = { coins: number }
-- What the totals count: the inventory before or after its step 3, the wallet before or after
-- the move, or nil for a slice the record does not hold.
type Counted = { coins: number? }?

local wallet = store.slice<<Wallet>>({
    key = "wallet",
    default = { coins = 0 },
    valuables = {
        coins = function(data)
            return data.coins
        end,
    },
    migrations = {
        -- 1: the coins of the inventory, as they stand after its step "itemsAsSet".
        {
            reads = { inventory = "itemsAsSet" },
            move = function(old: Wallet?, sources: { inventory: InventoryV2? })
                local held = if old then old.coins else 0
                local moved = if sources.inventory then sources.inventory.coins or 0 else 0
                return { coins = held + moved }
            end,
            -- Counted before and after the move: the load is refused if a coin is lost.
            totals = {
                coins = function(slices: { inventory: Counted, wallet: Counted }): number
                    local items, held = slices.inventory, slices.wallet
                    return (if items then items.coins or 0 else 0) + (if held then held.coins or 0 else 0)
                end,
            },
        },
    },
})
```

=== "Stored before"

    ```json
    {
      "data": { "inventory": { "coins": 40, "items": { "sword": true } } },
      "meta": { "versions": { "inventory": 2 } }
    }
    ```

=== "Stored after"

    ```json
    {
      "data": { "inventory": { "items": { "sword": true } }, "wallet": { "coins": 40 } },
      "meta": { "versions": { "inventory": 3, "wallet": 1 } }
    }
    ```

`move` gets the wallet as it was (nil for a player who has no wallet yet) and a copy of each slice it reads, by key (nil when the record does not hold it): give both the types of their old formats, as above. The library orders the steps of all slices so that each move sees its sources at the right step. `totals` counts what the move must not lose, before and after: a slice whose [`valuables`](../getting-started.md) hold an amount must declare them on every move into it, so a mistake in a move cannot create or destroy coins.

Add the move in the **same build** as the step that drops what it reads. A build that drops the coins without the move has lost them for every player it saves.

## Retiring or renaming a slice

A slice the game no longer uses is declared as retired, so the next save of each player removes its data:

<!-- example: migrations/retireSlice -->
```luau
-- The quests left the game. The next save of each player removes their data.
store.retiredSlice({ key = "quests" })
```

Renaming a slice is a move from a retired slice, which a move reads with the label `"retired"`. A step without types works too: its parameters are then untyped.

<!-- example: troubleshooting/renameSlice -->
```luau
return function(store: Kura.Store)
    -- The slice was declared with `key = "setting"` before: it is now retired.
    store.retiredSlice({ key = "setting" })
    -- The first step of the new slice moves the old data in, for every player who has it.
    return store.slice({
        key = "settings",
        default = { music = true },
        migrations = {
            {
                reads = { setting = "retired" },
                move = function(_, sources)
                    return sources.setting
                end,
            },
        },
    })
end
```

=== "Stored before"

    ```json
    { "data": { "setting": { "music": false } }, "meta": {} }
    ```

=== "Stored after"

    ```json
    { "data": { "settings": { "music": false } }, "meta": { "versions": { "setting": 1, "settings": 1 } } }
    ```

The retired slice keeps a version one above its steps, so a server still on the old build refuses that data (`NewerData`) instead of writing it back under the old key. A new player runs no move. A slice whose `valuables` give an amount needs its move to declare `totals`, as the wallet above.

## The rules

!!! warning "Never edit, remove or reorder a published step"
    The saved data only remembers a number. A player saved at version 2 never runs steps 1 and 2 again, so a fix to step 2 never reaches them, and a step removed or moved shifts every version after it. To correct a published step, append a new step that repairs the data.

- **Labels are permanent.** A move may read a slice after a label; renaming the label breaks that move.
- **A step is pure.** It computes from what it is given: no wait, no clock, no random number, no other slice except through `reads`. It can run on any server, and again if a load is retried.
- **A step can check its result.** Add `validate = function(value) ... end` to a step: a result it refuses stops the load with `MigrationFailed` before the next step runs. The last step is checked by the slice's own `validate`.
- **Rolling back a build** is safe for the data: an older build refuses to load data saved at a version it does not know (`NewerData`) instead of overwriting it.

!!! info "Compared with Lyra"
    [Lyra](https://github.com/paradoxum-games/lyra), another Roblox data library and a source of ideas for this one, migrates the whole record: each step has a name, and the record keeps the list of the names already applied. Kura migrates each slice on its own: a step is known by its position in its slice's list, and the record keeps one number per slice. A change that crosses slices is a move, declared by the slice that receives the data.

## Testing your steps

Steps run on real players' data, which you cannot see before the release. Two functions of the testing entry check them in your Lune specs and in CI: `Testing.snapshot` keeps a few samples of every slice at every version in your repository, and `Testing.checkMigrations` loads every kept sample of every past version in the current build, as a real load would:

<!-- example: studio/snapshots.replay -->
```luau
-- Loads every kept sample, of every past version, in this build.
Testing.checkMigrations({ declare = declareAll, folder = SNAPSHOTS, files = files, json = json })
```

It fails on a step that raises, a result `validate` refuses, a move added too late, and data that would not survive a save, naming the file and the sample. This is also what checks that each step accepts what the step before it produced. A kept snapshot also catches a published step that was edited or removed. The setup, with the file functions it takes, is in [Testing and resetting](studio-and-testing.md).

## When two builds run at once

While you publish an update, servers of the old and the new build run side by side, and a player can move from a new server back to an old one, which then refuses their data (`NewerData`) until it shuts down. For most changes that is fine: Roblox replaces the old servers within minutes. When it is not, migrate in two steps, with a way back for each step: see [Deploying a format change](deploying-a-format-change.md).
