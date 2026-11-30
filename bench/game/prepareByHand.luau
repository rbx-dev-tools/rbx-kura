-- What a careful game does itself, after a load, on a library that neither validates nor migrates
-- a record (requirements I4, S2, S3): it refuses data it cannot read, refuses a record on which
-- a migration it does not know ran, and runs the migrations of its build that the record lacks.
-- Returns the reason of a refusal, or nil when the session can be played.
--
-- The migrations run in place, on the live data, because that is all a game can do through such a
-- library: one that throws half way leaves the half it did.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("./GameTypes")
local sortedKeys = require("./sortedKeys")
local validateGameData = require("./validateGameData")

local function prepareByHand(build: GameTypes.Build, session: AdapterTypes.Session): string?
    local data = session.read()
    if build.brokenValidate or not validateGameData(data) then
        return "Corrupt"
    end
    local known: { [string]: boolean } = {}
    for _, name in build.migrations do
        known[name] = true
    end
    for _, name in sortedKeys(data.migrations) do
        if not known[name] then
            return "NewerData"
        end
    end
    for _, name in build.migrations do
        if not data.migrations[name] then
            local none: GameTypes.OperationArgs = {}
            local ok, applied = pcall(session.apply, `migration.{name}`, none)
            if not ok or applied ~= true then
                return "MigrationFailed"
            end
        end
    end
    return nil
end

return prepareByHand
