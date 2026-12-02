-- The configuration of an instance (design 9.1, 18): what `createStore` takes. Named by a game
-- as `Kura.Config`, through `KuraTypes`, which exports it under the same name.
local ControlTypes = require("./core/control/ControlTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local RecordsTypes = require("./core/records/RecordsTypes")
local ServiceTypes = require("./core/services/ServiceTypes")

export type Config = {
    -- The ports the instance runs on (design 3). Absent: the Roblox engine the script runs on
    -- (`findRobloxEngine`), which is what a game passes. A spec passes a memory world's
    -- (`world.server("server-a")`), a game that wants its own sinks the result of
    -- `createRobloxServices({ count = ..., fail = ..., log = ... })`.
    services: ServiceTypes.Services?,
    -- The name of the data store of this instance, required and used as is (N3, design 11.7):
    -- the main store has this name, and every other store of the instance derives from it
    -- (`<storeName>.world`, `<storeName>.quarantine`...). Letters, digits, underscores and dashes;
    -- short enough for every derived name to fit in 50 characters, checked here. A reset is a new
    -- store name. Studio safety is the game's choice: `if RunService:IsStudio() then
    -- "PlayerData-studio" else "PlayerData"`.
    storeName: string,
    -- The names of the stores derived from `storeName`, chosen by the game, each used as is:
    -- `{ world = "PD-w", quarantine = "PD-q", own = "PD-o" }`. A store left out keeps
    -- `<storeName>.<kind>`. Same characters as `storeName`; no two stores may share a name. When
    -- `storeName` changes (Studio, a reset), the chosen names must change with it.
    storeNames: NamingTypes.StoreNames?,
    -- Players isolated by configuration (N4), by user id: another profile under the same id, on a
    -- live server as in Studio, with no code change. `{ [1234567890] = { tester = "qa" } }`.
    testers: { [number]: NamingTypes.Override }?,
    -- States a reset of the data on a live server (N5): the new store name the manifest may list
    -- while it already lists others. Without it, the start fails there.
    acknowledgedReset: string?,
    -- The kinds of records beyond the profile and the world a game uses (N7, N8), with their
    -- bounds: `{ slot = { maxSlots = 5 }, member = { maxRecords = 50 } }`. Absent: none, and no
    -- index nor members zone exists. Every record of a kind renews at the period of the instance
    -- (`renewSeconds`); a period of its own per kind is not built yet.
    kinds: RecordsTypes.KindsConfig?,
    -- The options below are declared with their scopes and defaults in `ControlFormat` (C1, C2);
    -- an unknown name is refused. "Forced": always on in Studio and under the test world (C4).
    -- The rules of the records of this instance (C3): "session" by default, or "unlocked" for data
    -- with no value (settings), with no owner and no lease.
    mode: ControlTypes.Mode?,
    -- Where the records live (A18): "auto" by default, Roblox's data stores, and memory stores when
    -- one probing read in Studio says Studio has no access to them; "roblox", the data stores
    -- whatever Studio says (a load then fails as on an outage); "memory", memory stores, in Studio
    -- and tests only. Every Play then starts from the defaults. "readOnly", the real
    -- records read from Roblox and never written (no lease, no save, no release), changes kept in
    -- memory and dropped, in Studio and tests only. Never memory nor readOnly on a live server.
    storage: ControlTypes.StorageOption?,
    -- A player who joins starts from the defaults of every slice (design 35.4): the load that
    -- takes their record clears its slices, unless the record was released by a teleport of one
    -- of the game's servers, so what they do is kept across teleports. A slot or a member record
    -- follows the profile this server holds. The game decides where, for a test place:
    -- `freshOnJoin = game.PlaceId == DEV_PLACE_ID`. Off by default; refused with "unlocked".
    freshOnJoin: boolean?,
    -- A fresh read before every write that may commit (design 6.5). Off by default.
    freshReadBeforeWrite: boolean?,
    -- How new serializer entries and migration steps reach the stored data (S3, design 30.5): "atOnce",
    -- the default, writes every slice with its last serializer entry and at its last migration version,
    -- and an older server refuses those records before the lock. "twoStep" writes each slice in the
    -- newest pair of versions whose switch is on, so the previous build reads every record until
    -- a tool switches the new pairs on; it needs the switches module.
    rollout: ControlTypes.Rollout?,
    -- The share of the request budgets left to the game's own requests, from 0 to under 1 (E3).
    -- 0.5 by default. The library keeps its writes within the rest: when that is short, the
    -- periodic saves wait, up to twice their period, and `saveAsync` answers `Failed`.
    budgetReserve: number?,
    -- The renewal period, in seconds, from 10 (the default) to 30 (E3, E10): the periodic save of
    -- every record, so the most a crash loses. The lease is three periods, so a player whose
    -- server crashed waits up to three periods and 5 s to load; a longer period writes less.
    -- Outside that range, `createStore` raises. Servers that run different periods at once,
    -- during an update, stay safe: the lease is written in the record and a taker waits the
    -- longer one.
    renewSeconds: number?,
    -- Deep-freezes every value handed out, so a change in place raises. On by default, in Studio
    -- and in production alike (docs/values.md measures the cost); false turns it off outside
    -- Studio and the test world, where it is forced; a slice may set its own.
    freezeValues: boolean?,
    -- Refuses with an error a plain update that lowers a declared total (A3). Off by default: the
    -- update is applied and counted; forced.
    strictUpdates: boolean?,
    -- The largest encoded size of a slice, in bytes, for the slices that set none (E7).
    maxBytes: number?,
    -- Refuses a buffer in the stored value of every slice that sets nothing itself.
    refuseBuffers: boolean?,
    -- Emits the `debug` events of every protocol step to `report.log` (X7). Off by default.
    debug: boolean?,
    -- What `run` and `edit` get (A10): "copy" by default, or "clone"; a slice or an operation may
    -- set its own. In Studio a copy-mode write over about 1 ms warns once per slice.
    writes: ControlTypes.Writes?,
    -- The development checks of A11, off by default in production and forced in Studio and tests:
    -- each operation and edit run twice and compared, and each save replaying what was applied.
    doubleRun: boolean?,
    replayCheck: boolean?,
    -- Game code the library calls runs in a coroutine made for the call, and a yield refuses the
    -- call with `Yielded` (A12). On by default; forced.
    detectYields: boolean?,
    -- Checks each new value of a slice whole on its stored form, with its depth and the path of
    -- what is wrong, not on its new tables only (I6, design 20.4), so a serializer that writes a form a
    -- data store refuses is found at the edit that caused it. Off by default; forced; a slice may
    -- set its own.
    validateEveryWrite: boolean?,
    -- The views of this server (A17): how long one is answered from memory (30 seconds), how
    -- many records are kept (200), and how many reads they send in a minute at most (60).
    viewSeconds: number?,
    viewEntries: number?,
    viewReadsPerMinute: number?,
    -- What a load does with a record that holds a slice this build does not declare (A21, design
    -- 29.6): "keep" by default, today's behaviour; "refuse" answers `UnknownKeys` before the lock
    -- and writes nothing. A closed shape for one slice is its own strict `validate`.
    unknownSlices: ControlTypes.UnknownKeys?,
}

return nil
