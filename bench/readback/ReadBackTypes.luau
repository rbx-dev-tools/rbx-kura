-- Types of the property "what I write, I read back" (requirement A2, guard of the 1.0 promise):
-- random slices, random changes, a save, a release, and a load on another server.

-- One change a game makes to a slice, as data: the operation of the run takes it as its
-- arguments, a plain update applies it in its edit. `path` names a part of the value from the
-- slice's root, by its keys.
--   "set"     the number, string or boolean at `path` becomes `value`
--   "add"     the number at `path` grows by `value`
--   "remove"  the key at the end of `path` leaves its table: an item sold, a field dropped
--   "insert"  the table at `path` gains the key `key` with `value`: an item bought
--   "append"  the array at `path` gains `value` at its end
--   "pop"     the array at `path` loses its last element
export type ChangeKind = "set" | "add" | "remove" | "insert" | "append" | "pop"

export type Change = {
    kind: ChangeKind,
    path: { string | number },
    key: string?,
    value: unknown,
}

-- How one slice of a run is declared: its default, whether it fills inside nested tables
-- (`reconcile`), whether it gives its own permissive validator (else the one the default
-- infers, which refuses a change that drops a field the default has), and whether the build that
-- loads it last declares one migration step.
export type SliceShape = {
    key: string,
    default: { [string]: unknown },
    reconcile: boolean,
    ownValidator: boolean,
    migrated: boolean,
}

-- A change applied to a slice, through an operation or a plain update, and whether it was kept.
export type Applied = { slice: string, change: Change, through: "operation" | "update", kept: boolean }

-- What one run found: nil when every slice read back what the model expects, else the first
-- slice that differs, where, and the changes that led there.
export type Breach = {
    seed: number,
    slice: string,
    difference: string,
    shape: SliceShape,
    applied: { Applied },
}

return nil
