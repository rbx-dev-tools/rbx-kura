-- Types of the bench's own libraries: pieces that know nothing of the bench.

-- Reads the fields of one decoded JSON object by name, each to its type, and throws on the first
-- that is missing or of another type, naming it. `done` throws on a field none of the others read,
-- so nothing written is dropped on the way. Numbers are read from the exact text
-- `withExactNumbers` writes them as.
export type FieldReader = {
    number: (name: string) -> number,
    optionalNumber: (name: string) -> number?,
    text: (name: string) -> string,
    optionalText: (name: string) -> string?,
    boolean: (name: string) -> boolean,
    list: (name: string) -> { unknown },
    object: (name: string) -> { [unknown]: unknown },
    done: () -> (),
}

return nil
