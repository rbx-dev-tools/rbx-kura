-- Types of the value measures (docs/values.md): the sizes of the compact form against JSON, and
-- the cost of freezing every value handed out.

-- A slice value to measure, and where it comes from.
export type Profile = { name: string, source: string, value: unknown }

-- One profile's sizes, in bytes: as JSON (measureBytes), the packed buffer, and that buffer as the
-- data store counts it (base64 in a JSON object).
export type SizeRow = { name: string, source: string, json: number, packed: number, stored: number }

-- One profile's freeze costs, in microseconds per call. `load` freezes the whole value once;
-- `update` freezes the new parts of one typical edit; `check` is what the core already spends on
-- that edit (validator, isStorable and measureBytes, which walk the whole value); `edit` is the
-- edit itself (the clones the game makes).
export type FreezeRow = { name: string, tables: number, load: number, update: number, check: number, edit: number }

-- Whole sessions of a simulated server with freezing off and on: seconds of CPU for the same work.
export type SessionRow = { name: string, updates: number, off: number, on: number }

return nil
