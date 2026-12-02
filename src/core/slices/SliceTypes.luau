-- Types of the slices as the core keeps them: a declaration with its types erased, so one registry
-- holds the slices of every feature. The typed handle a game uses is `KuraTypes.Slice<T>`.
local ControlTypes = require("../control/ControlTypes")
local KuraTypes = require("../../KuraTypes")
local NamingTypes = require("../naming/NamingTypes")
local RecordTypes = require("../record/RecordTypes")

-- A slice declaration as the registry receives it: `KuraTypes.SliceDefinition<T>` with T
-- erased.
export type Definition = {
    key: string,
    -- Where the game declared it, "source:line" (A15).
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: ((value: unknown) -> boolean)?,
    migrations: { KuraTypes.Migration }?,
    -- One serializer or a list of them (`KuraTypes.SliceDefinition`), checked by `serializerList`.
    serializer: unknown?,
    maxBytes: number?,
    refuseBuffers: boolean?,
    -- Fills inside nested tables at load, not only a missing top-level field (A2).
    reconcile: boolean?,
    -- The settings of the slice (design 18.1), resolved by `createStore`; a registry built by
    -- hand gets the defaults.
    freezeValues: boolean?,
    writes: ControlTypes.Writes?,
    doubleRun: boolean?,
    replayCheck: boolean?,
    validateEveryWrite: boolean?,
    -- What a player can buy, trade or lose, by name (A3, I1, design 35.7): each function gives an
    -- amount or a set of ids, its type erased.
    valuables: { [string]: KuraTypes.Valuable<unknown> }?,
    -- The kind of record that holds the slice (N7); nil for a profile and a world record.
    kind: NamingTypes.RecordKind?,
}

-- A declared slice, every optional part resolved.
export type Entry = {
    key: string,
    -- The kind of record that holds the slice (N7): nil for a profile and a world record, as
    -- before version 8 (`holdsSlice`).
    kind: NamingTypes.RecordKind?,
    site: string?,
    default: unknown,
    studio: unknown?,
    validate: (value: unknown) -> boolean,
    -- Where a value the inferred validator refuses first differs from the default (A2); nil for a
    -- validator the game gave, which says only yes or no.
    explain: ((value: unknown) -> string?)?,
    -- Its valuables by name, declared with the slice (`declareValuables`, design 35.7).
    valuables: { [string]: Valuable },
    -- The steps of the slice, in order: the position of a step is its version (S2).
    migrations: { KuraTypes.Migration },
    -- Every serializer entry, oldest first: a load decodes with the entry of the stored serializer version,
    -- and `serialize` is the last one's, what saves write (S4). Empty for a slice stored as it is.
    serializers: { Serializer },
    serialize: ((value: unknown) -> unknown)?,
    maxBytes: number,
    -- Refuses a buffer in the stored form (isStorable).
    refuseBuffers: boolean,
    -- Whether a load fills inside nested tables from the default (A2, `fillFromDefault`).
    reconcile: boolean,
    -- The JSON encoder of the services, whose length is the size of a stored value (measureBytes).
    encodeJson: ((value: unknown) -> string)?,
    -- Every value handed out is deep-frozen (A10); off only where a live game turned it off.
    freezeValues: boolean,
    -- What `run` and `edit` get, unless an operation says otherwise (design 19.2).
    writes: ControlTypes.Writes,
    -- The development checks of A11 (design 20.1, 20.2).
    doubleRun: boolean,
    replayCheck: boolean,
    -- Each new value is checked whole on its stored form, with its depth and the path of what is
    -- wrong (I6, design 20.4), instead of on its new tables only.
    validateEveryWrite: boolean,
    -- The frozen tables of this slice's values already checked, with their estimated size in
    -- bytes (design 19.4): weak, so a table no value holds any more is forgotten.
    checked: { [unknown]: number },
    -- How many tables deep each of those tables is, so a table the check skips still counts for
    -- the depth of the value it is put in (E7). Weak as well.
    heights: { [unknown]: number },
    -- The size of the stored form of each value of the slice that was measured, by the value
    -- (`sliceBytes`). Weak as well.
    sizes: { [unknown]: number },
}

-- A serializer entry with its type erased.
export type Serializer = { serialize: (value: unknown) -> unknown, deserialize: (stored: unknown) -> unknown }

-- A slice that left the game (S6, `declareRetired`): what brings its stored value to where its
-- moves read it. It is never created, never handed out, and its data leaves the key with the save
-- that stores the result of its moves, its migration version one above its list.
export type Retired = {
    key: string,
    kind: NamingTypes.RecordKind?,
    site: string?,
    migrations: { KuraTypes.Migration },
    serializers: { Serializer },
}

-- What a load needs of a declared slice, live or retired: its two lists, and the kind of record
-- that holds it (N7, `holdsSlice`).
export type Lists = {
    key: string,
    kind: NamingTypes.RecordKind?,
    migrations: { KuraTypes.Migration },
    serializers: { Serializer },
}

-- A pair of versions of a slice (design 30.5): the entry of its serializer list and the step of its
-- migration list a stored value is at.
export type Pair = { serializer: number, version: number }

-- One step of one slice: the `version`-th step of the slice `key`.
export type StepRef = { key: string, version: number }

-- The declarations once every slice is declared (design 30.4, 30.6, `sealDeclarations`).
export type Seal = {
    -- Why the declarations cannot work together, or nil: the first check that failed.
    problem: string?,
    -- Whether a live server reported `problem` already: it does so once.
    reported: boolean,
    -- Every step of every slice, in the one order a load runs them in (`orderSteps`).
    order: { StepRef },
    -- The version of the step each move reads its sources after: by slice, by version of the
    -- move, by source. A retired source is read after its last step.
    reads: { [string]: { [number]: { [string]: number } } },
    -- The retired slices whose data a live slice receives by a move, by the live slice: a
    -- reservation of a plug-in stored under the old name still holds on the new one.
    renamedFrom: { [string]: { string } },
}

-- Where the steps of one load stand (`runSteps`), on the copy of every declared slice, live or
-- retired.
export type Walk = {
    -- The value of each slice, nil for a slice the record did not hold until a move gave it one.
    values: { [string]: unknown },
    -- The version each slice is at: its stored version, or where it starts when the record did
    -- not hold it (design 30.3, step 4).
    positions: { [string]: number },
    -- Whether the record held the slice's data.
    held: { [string]: boolean },
    -- How many steps of each slice this load ran.
    ran: { [string]: number },
}

export type Registry = {
    slices: { [string]: Entry },
    -- The keys in the order the slices were declared: loads and saves walk them in that order.
    order: { string },
    -- The slices that left the game, by key, and their keys in the order they were declared
    -- (`declareRetired`): nil while there is none.
    retired: { [string]: Retired }?,
    retiredOrder: { string }?,
    -- Set once, at the first load or check (`sealDeclarations`); no slice is declared after it.
    seal: Seal?,
    -- What sealed the declarations, for the error of a slice declared later (A15): "the first
    -- load, of 1234567890 at Main.server:12", "bindPlayersAsync at Main.server:9", "checkMigrations".
    sealedBy: string?,
    -- The kind of each valuable name any slice declares (design 35.7): a name adds up across
    -- slices, so it has one kind in the whole registry. Nil until a slice declares one.
    valuableKinds: { [string]: ValuableKind }?,
    -- The JSON encoder of the services, handed to every slice declared here.
    encodeJson: ((value: unknown) -> string)?,
    -- Whether the game code of the slices runs through the yield check (A12): on when nil.
    detectYields: boolean?,
    -- How new entries and steps reach the stored data (S3, design 30.5): "atOnce" when nil.
    rollout: ControlTypes.Rollout?,
    -- Whether a slice of a record this build does not declare refuses the load (A21): keep when nil.
    unknownSlices: ControlTypes.UnknownKeys?,
    -- Whether the switch of a pair of versions is on, `schema.<slice>.serializer<c>.v<m>`: nil while the
    -- switches cannot be read. Given by the switches module when it registers (`Plugin.switchOn`);
    -- `rollout = "twoStep"` is refused at the seal without it.
    switchOn: ((name: string) -> boolean?)?,
    -- The pair each slice was last written in while the switches could be read, on this server:
    -- what a save writes while they cannot be (`writePair`).
    lastPairs: { [string]: Pair }?,
}

-- Why a load refuses a record it read: written by a newer format, a migration that threw, or a
-- value that is not what the slice declares: the problems of a record, and one of the slices; or
-- game code (a serializer, a migration, a validator) that yielded (A12).
export type LoadRefusal = RecordTypes.Problem | "MigrationFailed" | "Yielded" | "UnknownKeys"

-- Why a new value of a slice is not kept (`checkSlice`).
export type CheckRefusal = "Invalid" | "TooLarge"

-- What `prepareLoad` makes of a record: the data a session will hold, or a refusal.
export type Prepared = {
    ok: boolean,
    -- Why not, when not ok, and what went wrong.
    reason: LoadRefusal?,
    detail: string?,
    -- Every declared slice by its key, decoded, migrated and filled.
    data: { [string]: unknown },
    -- The migration version and the serializer version of each declared slice, by key, as the session
    -- will write them (design 30.3): the length of its lists, with `rollout = "atOnce"`.
    versions: { [string]: number },
    serializers: { [string]: number },
    -- The pair each live slice the record held was stored at: what a save writes with
    -- `rollout = "twoStep"` while the switches cannot be read and this server never could
    -- (`writePair`).
    held: { [string]: Pair },
    -- The keys of the slices whose steps this load ran, and of the retired slices whose stored
    -- number is not yet one above their list: the unlocked mode writes them with its first save
    -- (C3).
    migrated: { string },
    -- The keys the next save removes from the key, with their numbers from `versions` and `serializers`:
    -- every retired slice (design 30.3, step 7), whether or not the record held its data.
    removed: { string }?,
}

-- The slice a load found in the record that no one declares (A21).
export type UnknownKey = { slice: string }

-- What a slice became in a write: the live value that was encoded, the stored form its serializer gave,
-- and the pair of versions it was written in (design 30.5). While the live value is that same table
-- and the pair is the one to write, the stored form is still the one to write (E10). `bytes` is the
-- length of its JSON, once a save measured it (`recordBytes`).
export type StoredForm = { live: unknown, stored: unknown, pair: Pair, bytes: number? }

-- What a valuable measures (design 35.7): an amount, lowered only through an operation, or a set
-- of unique ids, none dropped without an operation and none held twice. The first call, on the
-- default, fixes it, and it never changes.
export type ValuableKind = "amount" | "unique"

-- A valuable as the registry keeps it: the game's function, its type erased, and its kind.
export type Valuable = { kind: ValuableKind, measure: (data: unknown) -> unknown }

-- What the valuables of a slice give for one of its values: each amount by name, and the ids each
-- unique valuable holds, by name.
export type Measure = { amounts: { [string]: number }, uniques: { [string]: { [string]: boolean } } }

-- The size of a value of a slice that is not a table, kept with that value: a string is compared
-- by value, so one pair per slice and session serves every edit of the other slices.
export type ScalarSize = { value: unknown, bytes: number }

-- One step in the graph that orders the steps of a load (`orderSteps`).
export type OrderNode = {
    key: string,
    version: number,
    rank: number,
    waiting: number,
    after: { OrderNode },
    before: { OrderNode },
    placed: boolean,
}

return nil
