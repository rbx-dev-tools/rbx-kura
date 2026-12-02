-- The build of the game a server runs when a scenario says nothing: data version 1, no migration,
-- no bug. A scenario gives the fields it changes.
local GameTypes = require("./GameTypes")

type Changes = GameTypes.BuildChanges

local function createBuild(changes: Changes?): GameTypes.Build
    local given: Changes = changes or {}
    return {
        name = given.name or "build1",
        dataVersion = given.dataVersion or 1,
        acknowledgedReset = given.acknowledgedReset == true,
        migrations = given.migrations or {},
        codecs = given.codecs or 0,
        rollout = given.rollout or "atOnce",
        brokenValidate = given.brokenValidate == true,
        leak = given.leak or 0,
        renewSeconds = given.renewSeconds,
    }
end

return createBuild
