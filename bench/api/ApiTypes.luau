-- The types of the API snapshot (`lune run api`, CONTRIBUTING.md "The public API").

-- One `export type` of a file: its name, its generic parameters as written (`<T>`, or ""), and
-- its body with the comments removed and the spaces collapsed.
export type Declaration = { name: string, params: string, body: string }

-- One public entry of the repository: the name its lines start with, and its file.
export type Entry = { name: string, path: string }

return nil
