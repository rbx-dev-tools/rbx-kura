-- Types of the store: what the synchronous calls answer inside the core, before the public table
-- gives them their typed shape (`PlayerDataTypes.Result<R>`).

-- The answer of a call on a session's memory, with its types erased.
export type Outcome = {
    ok: boolean,
    -- Set when not ok: "NotLoaded", "Releasing", "Closing", "Refused", "Frozen", "Invalid",
    -- "TooLarge", "SeveralRecords".
    reason: string?,
    detail: unknown?,
    -- Set when ok: the new value of an update, the result of an operation.
    value: unknown,
}

-- One change of a slice, ready to be kept: what `applyAll` gathers before it commits anything.
export type Change = {
    slice: string,
    old: unknown,
    new: unknown,
    operation: string,
}

-- The change of an update, with its types erased: the new value, or nil to change nothing.
export type Edit = (data: unknown) -> unknown

return nil
