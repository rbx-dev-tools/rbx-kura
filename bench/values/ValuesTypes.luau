-- Types of the value measures (docs/values.md): the sizes of the compact form against JSON, and
-- the cost of freezing every value handed out.

-- A slice value to measure, and where it comes from.
export type Profile = { name: string, source: string, value: unknown }

-- One profile's sizes, in bytes: as JSON (measureBytes), the packed buffer, that buffer in plain
-- base64 in its JSON object, and that buffer as JSONEncode writes it (compressed when it gains).
export type SizeRow = {
    name: string,
    source: string,
    json: number,
    packed: number,
    base64: number,
    stored: number,
}

-- One profile's freeze costs, in microseconds per call. `load` freezes the whole value once;
-- `update` freezes the new parts of one typical edit; `check` is what the core already spends on
-- that edit (validator, isStorable and measureBytes, which walk the whole value); `edit` is the
-- edit itself (the clones the game makes).
export type FreezeRow = { name: string, tables: number, load: number, update: number, check: number, edit: number }

-- One configuration of the development checks and writing mode (docs/values.md, section 6), and
-- what an operation of the realistic inventory costs under it: microseconds per `apply`, and per
-- operation of the save that replays them.
export type DevCheckRow = { name: string, apply: number, save: number }

-- The check of one edit of a profile (design 19.4), in microseconds: the whole value walked and
-- measured by the encoder, as before, and only the tables new since the last value.
export type CheckRow = { name: string, bytes: number, full: number, incremental: number }

-- What one way of calling a function of the game costs, in microseconds per call (design 20.3).
export type CallRow = { name: string, micros: number }

-- Whole sessions of a simulated server with freezing off and on: seconds of CPU for the same work.
export type SessionRow = { name: string, updates: number, off: number, on: number }

return nil
