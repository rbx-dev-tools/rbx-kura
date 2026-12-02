# Migrations: changing your data over time

Your game changes after release: a field is added, renamed or split, coins move from one slice to another, a feature leaves the game. The players' saved data still has the old shape. This page shows how each slice brings old data to the new shape, on its own, the first time each player loads.

## How it works

Each slice has an optional list of **migration steps**. A step is a function from the data as the previous build saved it to the data as this build wants it. Its position in the list is its **version**: the first step is version 1, the second version 2.

The saved data of each player remembers the version each slice is at. When a player loads, the library runs the steps above that version, in order, then saves the result with the new version. So:

- **each step runs once per player**, at their first load with the build that added it, on whichever server that is;
- a player who skipped several updates runs every step they missed, in order;
- **a new player runs no step**: they start from the `default`, which is already in the newest shape.

The steps run on a copy, before the player is loaded. If one fails (it raises, or a check refuses its result), the load is refused with `MigrationFailed`, nothing is written, and the saved data stays as it was: fix the step and publish again.

## Adding a field needs nothing

Add the field to the `default`, and that is all:

<!-- example: migrations/addField -->
```luau
type Coins = { balance: number, gems: number }
local coins = store.slice<<Coins>>({
    key = "coins",
    -- `gems` is new in this build. A player saved before it gets `gems = 0` at their next load.
    default = { balance = 0, gems = 0 },
})
```

At every load, a field the saved data lacks is filled in from the `default`, inside nested tables too. A list (an array) is left as it is, and a field the default does not name is kept. So you need a step only when the data must **change**: a field renamed, moved, split or given another type, or removed for good.

## Renaming or transforming a field

A step has an `up` function. It gets the saved data as `unknown`, since it is the shape of an older build that your types no longer describe, and returns the new data. A small helper reads it as a table; write it once and share it between your steps:

<!-- example: migrations/fieldsOf -->
```luau
-- A step gets the stored value as `unknown`: this reads it as a table of fields.
local function fieldsOf(value: unknown): { [string]: unknown }
    if type(value) == "table" then
        -- The check above proved a table; Luau refines it to `table`, which it will not index.
        return value :: { [string]: unknown }
    end
    return {}
end
```

Here the field `gold` becomes `coins`:

<!-- example: migrations/renameField -->
```luau
type Inventory = { coins: number, items: { string } }
local inventory = store.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0, items = {} },
    migrations = {
        -- 1: the field `gold` is called `coins` from this build on.
        {
            label = "goldIsCoins",
            up = function(old: unknown): unknown
                local fields = fieldsOf(old)
                fields.coins, fields.gold = fields.gold, nil
                return fields
            end,
        },
    },
})
```

`up` gets a copy, so it may change it in place. A player saved without `gold` gets `coins = nil` from the step, then `coins = 0` from the default. The `label` is optional: it names the step in error messages, and a move from another slice can read this slice right after it (below). Giving every step a label costs nothing.

## Several steps

The next update turns the list of items into a set. Append a second step after the first one, and leave the first exactly as it was:

<!-- example: migrations/secondStep.step -->
```luau
-- 2: the items were a list of names; they are a set, name -> true.
{
    label = "itemsAsSet",
    up = function(old: unknown): unknown
        local fields = fieldsOf(old)
        local set: { [string]: boolean } = {}
        for _, name in fieldsOf(fields.items) do
            if type(name) == "string" then
                set[name] = true
            end
        end
        fields.items = set
        return fields
    end,
},
```

A player saved before the rename runs both steps; a player saved by the previous build runs only the second.

## Moving data between slices

A slice can take data from another one with a **move**: a step with `reads` and `move` instead of `up`. Here the coins leave the inventory for a new slice, the wallet. Two changes go in the same build. The inventory appends a step that drops the coins:

<!-- example: migrations/moveToWallet.drop -->
```luau
-- 3: the coins went to the wallet (its step 1), which read them right after step 2.
{
    label = "coinsMoved",
    up = function(old: unknown): unknown
        local fields = fieldsOf(old)
        fields.coins = nil
        return fields
    end,
},
```

And the wallet's first step reads the inventory as it stands right after its step `"itemsAsSet"`, before the coins are dropped:

<!-- example: migrations/moveToWallet.wallet -->
```luau
local function coinsIn(value: unknown): number
    local coins = fieldsOf(value).coins
    return if type(coins) == "number" then coins else 0
end

type Wallet = { coins: number }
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
            move = function(old: unknown, sources: { [string]: unknown }): unknown
                return { coins = coinsIn(old) + coinsIn(sources.inventory) }
            end,
            -- Counted before and after the move: the load is refused if a coin is lost.
            totals = {
                coins = function(slices: { [string]: unknown }): number
                    return coinsIn(slices.inventory) + coinsIn(slices.wallet)
                end,
            },
        },
    },
})
```

`move` gets the wallet as it was (nil for a player who has no wallet yet) and a copy of each slice it reads. The library orders the steps of all slices so that each move sees its sources at the right step. `totals` counts what the move must not lose, before and after: a slice whose [`valuables`](../getting-started.md) hold an amount must declare them on every move into it, so a mistake in a move cannot create or destroy coins.

Add the move in the **same build** as the step that drops what it reads. A build that drops the coins without the move has lost them for every player it saves.

## Retiring or renaming a slice

A slice the game no longer uses is declared as retired, so the next save of each player removes its data:

<!-- example: migrations/retireSlice -->
```luau
-- The quests left the game. The next save of each player removes their data.
store.retiredSlice({ key = "quests" })
```

Renaming a slice is a move from a retired slice, which a move reads with the label `"retired"`:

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

## The rules

!!! warning "Never edit, remove or reorder a published step"
    The saved data only remembers a number. A player saved at version 2 never runs steps 1 and 2 again, so a fix to step 2 never reaches them, and a step removed or moved shifts every version after it. To correct a published step, append a new step that repairs the data.

- **Labels are permanent.** A move may read a slice after a label; renaming the label breaks that move.
- **A step is pure.** It computes from what it is given: no wait, no clock, no random number, no other slice except through `reads`. It can run on any server, and again if a load is retried.
- **A step can check its result.** Add `validate = function(value) ... end` to a step: a result it refuses stops the load with `MigrationFailed` before the next step runs. The last step is checked by the slice's own `validate`.
- **Rolling back a build** is safe for the data: an older build refuses to load data saved at a version it does not know (`NewerData`) instead of overwriting it.

## Testing your steps

Steps run on real players' data, which you cannot see before the release. Two functions of the testing entry check them in your Lune specs and in CI: `Testing.snapshot` keeps a few samples of every slice at every version in your repository, and `Testing.checkMigrations` loads every kept sample of every past version in the current build, as a real load would:

<!-- example: studio/snapshots.replay -->
```luau
-- Loads every kept sample, of every past version, in this build.
Testing.checkMigrations({ declare = declareAll, folder = SNAPSHOTS, files = files, json = json })
```

It fails on a step that raises, a result `validate` refuses, a move added too late, and data that would not survive a save, naming the file and the sample. A kept snapshot also catches a published step that was edited or removed. The setup, with the file functions it takes, is in [Testing and resetting](studio-and-testing.md).

## When two builds run at once

While you publish an update, servers of the old and the new build run side by side, and a player can move from a new server back to an old one, which then refuses their data (`NewerData`) until it shuts down. For most changes that is fine: Roblox replaces the old servers within minutes. When it is not, migrate in two steps, with a way back for each step: see [Deploying a format change](deploying-a-format-change.md).
