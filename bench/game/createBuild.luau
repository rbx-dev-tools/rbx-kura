-- The build of the game a server runs when a scenario says nothing: data version 1, no migration,
-- no bug. A scenario gives the fields it changes.
local GameTypes = require("./GameTypes")

export type Changes = {
    name: string?,
    dataVersion: number?,
    acknowledgedReset: boolean?,
    migrations: { string }?,
    brokenValidate: boolean?,
    leak: number?,
}

local function createBuild(changes: Changes?): GameTypes.Build
    local given: Changes = changes or {}
    return {
        name = given.name or "build1",
        dataVersion = given.dataVersion or 1,
        acknowledgedReset = given.acknowledgedReset == true,
        migrations = given.migrations or {},
        brokenValidate = given.brokenValidate == true,
        leak = given.leak or 0,
    }
end

return createBuild
