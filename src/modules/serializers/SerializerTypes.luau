-- Types of the serializers module (requirement S4, design 10): the serializer a slice declares, and the
-- element type of the fields of a record.
local KuraTypes = require("../../KuraTypes")

export type Serializer<T> = KuraTypes.Serializer<T>

-- A serializer of any one field of a record, as `recordSerializer` takes them: the entry type of a serializer
-- list, defined with the public types (design 30.7). It stays inside the record: the serializer a record
-- returns is typed by its shape (recordSerializer), and its round-trip spec checks the fields.
export type AnySerializer = KuraTypes.AnySerializer

return nil
