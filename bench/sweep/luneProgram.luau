-- The program a sweep starts its workers with: the one given (`--lune`), else the `LUNE`
-- environment variable, else `lune` on the path. Lune does not tell a script where its own
-- executable is.
local process = require("@lune/process")

local function luneProgram(given: string?): string
    return given or process.env.LUNE or "lune"
end

return luneProgram
