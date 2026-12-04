# Deploying a format change

When you publish an update, the old servers do not stop at once: for a few minutes, servers of the old build and of the new one run side by side, and a player can move from one to the other. This page is about an update that changes **how a slice is stored**: a new [migration step](migrations.md) or a new serializer entry. It answers one question: what happens to a player who played on a new server, then lands on an old one?

There are two ways, and the first needs nothing from you.

| | The default (`atOnce`) | Two steps (`twoStep`) |
|---|---|---|
| You write | the migration step | the step, its way back (`down`), and a `rolloutSwitch` over your live settings |
| An old server meets newer data | turns the player away: they rejoin | loads it normally |
| Use it | before release, and for most updates | a released game where a player must never be turned away |

## The default: old servers turn newer data away

You write the migration step, publish, and that is all:

<!-- example: rollout/atOnceGame -->
```luau
-- Build 2. Nothing to turn on: `rollout = "atOnce"` is the default.
local store = Kura.createStore({ storeName = "mygame" })

-- The format of version 0, as build 1 saved it.
type InventoryV0 = { gold: number? }

type Inventory = { coins: number }
local inventory = store.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0 },
    migrations = {
        -- 1: `gold` is called `coins` from build 2 on.
        {
            up = function(old: InventoryV0)
                return { coins = old.gold or 0 }
            end,
        },
    },
})
```

A build 2 server runs the step at the player's first load and saves the new format at once. A build 1 server that meets this data later does not understand version 1, so it refuses the load **before writing anything**:

A **Stored** tab shows `data` and the `meta` field the change touches; the other fields of `meta` (the session lock, the clock) are left out.

=== "Answer (on a build 1 server)"

    ```lua
    -- store.loadAsync(userId), or the load bindPlayers runs:
    { ok = false, reason = "NewerData" }
    -- and in the output:
    -- [kura] LoadFailed mygame/u1234567890: the load is refused (NewerData): the record holds
    -- slice "inventory" at migration version 1, and this build declares 0 steps
    ```

=== "Stored before"

    ```json
    { "data": { "inventory": { "gold": 7 } }, "meta": {} }
    ```

=== "Stored after (build 2 saved it)"

    ```json
    { "data": { "inventory": { "coins": 7 } }, "meta": { "versions": { "inventory": 1 } } }
    ```

### What the player sees

| When | What happens | What the player sees |
|---|---|---|
| You publish build 2 | New servers start on build 2; the old ones keep running build 1. | Nothing. |
| The player joins a build 2 server | The step runs; their data is saved at version 1. | They play normally. |
| They move to a build 1 server (a friend's server, a teleport) | The load answers `NewerData`; nothing is written. `bindPlayers` sends them away with your `loadFailed` message. | "Your data could not be loaded. Please rejoin." They rejoin, and land on a new server. |
| A few minutes later | The old servers have closed as they emptied, or when you restarted them for the update. | Nothing: every server reads version 1. |

Nothing is lost at any moment: a server never writes over data it does not understand. The cost is a player who may be turned away once while old servers remain. A **rollback** to build 1 has the same cost, for longer: every player that build 2 saved is turned away until you publish a build that has the step again.

## Two steps: old servers keep reading

With `rollout = "twoStep"`, build 2 **reads** the new format at once but keeps **writing** the old one, until you say every server runs build 2. An old server then never sees data it does not understand, and a rollback loses nothing. Each step gives the way back, `down`, and the instance needs [`rolloutSwitch`](../reference/options.md#rollout), a function that says which formats are switched on:

<!-- example: rollout/twoStepGame -->
```luau
local store = Kura.createStore({
        storeName = "mygame",
        rollout = "twoStep",
        -- Whether a pair of versions is on, from your live settings. Never yields.
        rolloutSwitch = function(name: string): boolean?
                return pairsOn[name] == true
        end,
})

-- The format of version 0, as the build before this one saved it.
type InventoryV0 = { gold: number? }

type Inventory = { coins: number }
local inventory = store.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0 },
    migrations = {
        -- 1: `gold` is called `coins`. `down` is the way back to version 0, the shape the
        -- build before this one reads: pure, given a copy, never yields.
        {
            up = function(old: InventoryV0)
                return { coins = old.gold or 0 }
            end,
            down = function(new: Inventory)
                return { gold = new.coins }
            end,
        },
    },
})
```

=== "Stored while build 1 servers remain"

    ```json
    { "data": { "inventory": { "gold": 6 } }, "meta": {} }
    ```

=== "Stored once you switched the new format on"

    ```json
    { "data": { "inventory": { "coins": 6 } }, "meta": { "versions": { "inventory": 1 } } }
    ```

### What the player sees

| When | What happens | What the player sees |
|---|---|---|
| Once, beforehand | `twoStep` is in the live build, and its pairs are switched on. | Nothing. |
| You publish build 2 | Build 2 loads either format, and saves the old one through `down`. | Nothing, on any server. |
| They move to a build 1 server | It reads what build 2 saved, as its own. | Nothing. |
| Every server runs build 2: you switch its pairs on | Every server saves the new format once its `rolloutSwitch` says so. | Nothing. |
| You publish build 3 | It starts again at "You publish". | Nothing. |

After that, a rollback to build 1 turns away the players saved since, as the default does: run it only once you will not roll back.

### Switching a format on

`store.schema()` gives the newest format of every slice of the build it runs in, with the name of its pair in the field `switch`: those are the names your `rolloutSwitch` must answer `true` for. While it answers `nil` (your settings are not loaded yet), a server keeps writing what it wrote last, so a missing answer never moves a slice to a newer format.

### How it works

Each slice is stored in a **pair of versions**: the entry of its serializer list that encoded it, and the number of migration steps its value went through. A build's newest pair is the length of both lists. Each pair has a name, `schema.<slice>.serializer<c>.v<m>`. With `twoStep`, a save writes each slice in the newest pair whose switch is on: it runs the `down` of each step from the newest version back to that pair, on a copy, then that pair's serializer entry. When no switch of the slice is on, or the newest pair's is, it writes the newest pair.

Without `rolloutSwitch`, `twoStep` raises at the first load in Studio, and every load is refused on a live server. A `down` that raises makes that save write the newest pair instead: it warns and counts `slices.down.failed`, and the save is never lost.

### What cannot go in two steps

- **A step with no `down`**: its slice writes its newest pair at once, as with the default.
- **A move between slices** cannot declare `down` (the way back would need the other slice), nor can the step of the source that drops what moved: both slices write their newest pair at once. Publish a move when a short refusal on old servers is acceptable.

## Testing it

`Testing.checkMigrations` ([Migrations](migrations.md#testing-your-steps)) replays every kept sample through the current build, then writes each loaded value back in every older pair a build wrote, through the `down` steps, and loads it again: a way back that loses or changes something fails, naming the file, the sample and the pair.

## Refusing slices the build does not know

By default a build keeps a slice it does not declare (one a newer build added, one an old build left) and saves it again untouched. `unknownSlices = "refuse"` turns such a load away with `UnknownKeys` instead, which finds a slice removed by mistake. While two builds run, or with `twoStep`, leave it at `"keep"`: a refusing build would turn away what the newer build wrote. See [Options](../reference/options.md#unknownslices).
