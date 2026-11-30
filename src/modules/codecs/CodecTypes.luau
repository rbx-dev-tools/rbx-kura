-- Types of the codecs module (requirement S4, design 10): the codec a slice declares, and the
-- element type of the fields of a record.
local PlayerDataTypes = require("../../PlayerDataTypes")

export type Codec<T> = PlayerDataTypes.Codec<T>

-- A codec of any one field of a record, as `recordCodec` takes them. Each field has its own value
-- type, and `Codec<T>` is invariant in T (T is both what `encode` takes and what `decode` returns),
-- so neither `Codec<unknown>` nor a union accepts a `Codec<Vector3>` next to a `Codec<number>`:
-- `any` is the only element type that holds them all. It stays inside the record: the codec a
-- record returns is typed by its shape (recordCodec), and its round-trip spec checks the fields.
export type AnyCodec = Codec<any>

return nil
