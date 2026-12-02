-- Types of the codecs module (requirement S4, design 10): the codec a slice declares, and the
-- element type of the fields of a record.
local KuraTypes = require("../../KuraTypes")

export type Codec<T> = KuraTypes.Codec<T>

-- A codec of any one field of a record, as `recordCodec` takes them: the entry type of a codec
-- list, defined with the public types (design 30.7). It stays inside the record: the codec a record
-- returns is typed by its shape (recordCodec), and its round-trip spec checks the fields.
export type AnyCodec = KuraTypes.AnyCodec

return nil
