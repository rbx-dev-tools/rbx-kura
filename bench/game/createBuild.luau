-- The build of the game a server runs when a scenario says nothing: store name version 1, no migration,
-- no bug. A scenario gives the fields it changes.
local GameTypes = require("./GameTypes")

type Changes = GameTypes.BuildChanges

local function createBuild(changes: Changes?): GameTypes.Build
    local given: Changes = changes or {}
    return {
        name = given.name or "build1",
        storeVersion = given.storeVersion or 1,
        acknowledgedReset = given.acknowledgedReset == true,
        migrations = given.migrations or {},
        serializers = given.serializers or 0,
        rollout = given.rollout or "atOnce",
        brokenValidate = given.brokenValidate == true,
        leak = given.leak or 0,
        renewSeconds = given.renewSeconds,
        freshOnJoin = given.freshOnJoin == true,
    }
end

return createBuild
