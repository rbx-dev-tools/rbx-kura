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

-- One `require` a source file makes: the file that makes it and the path it names.
export type Required = { from: string, path: string }

-- Every file a set of entry files loads through `require("...")`, read from the sources
-- (`requireGraph`): the files, the first file that required each of them (none for an entry), the
-- relative requires that name no file, and the requires that are not relative (a library of Lune
-- such as `@lune/fs`), which nothing but Lune can load.
export type RequireGraph = {
    files: { [string]: boolean },
    requiredBy: { [string]: string },
    missing: { Required },
    foreign: { Required },
}

-- A Roblox global a source names (`findGlobalReads`): which one, and on which line.
export type GlobalRead = { name: string, line: number }

return nil
