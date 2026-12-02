-- The round trip of every live slice a load gave (S9, design 30.8): the value through the newest
-- serializer entry (as it is when the slice has none) and the game's JSON, then decoded again, must
-- give the same value. Each failure goes to `problems`, after `where`.
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local callGame = require("../libraries/callGame")
local decodeSnapshot = require("./decodeSnapshot")
local deepCopy = require("../libraries/deepCopy")
local describeDifference = require("./describeDifference")
local throughJson = require("./throughJson")

local function checkRoundTrips(
    registry: SliceTypes.Registry,
    data: { [string]: unknown },
    json: TestingTypes.Json,
    where: string,
    problems: { string }
)
    for _, key in registry.order do
        local entry = registry.slices[key]
        local value = data[key]
        if value == nil then
            continue
        end
        local stored: unknown = deepCopy(value)
        local encode = entry.serialize
        if encode ~= nil then
            local failure, encoded = callGame(true, encode, stored)
            if failure ~= nil then
                table.insert(problems, `{where}: slice {key} does not encode: {failure.message}`)
                continue
            end
            stored = encoded
        end
        local back, refused = throughJson(json, stored)
        if refused ~= nil then
            table.insert(problems, `{where}: slice {key} does not go through JSON: {refused}`)
            continue
        end
        local decoded: unknown = decodeSnapshot(back)
        local last = entry.serializers[#entry.serializers]
        if last ~= nil then
            local failure, again = callGame(true, last.deserialize, decoded)
            if failure ~= nil then
                table.insert(problems, `{where}: slice {key} does not decode what it encoded: {failure.message}`)
                continue
            end
            decoded = again
        end
        local difference = describeDifference(value, decoded)
        if difference ~= nil then
            table.insert(problems, `{where}: slice {key} does not survive a save and a load, {difference}`)
        end
    end
end

return checkRoundTrips
