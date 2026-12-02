-- The samples of a live slice as a snapshot file keeps them (design 30.8): its default, its studio
-- value when it has one, then the samples the game gives for it, each encoded by the newest serializer
-- entry (as it is when the slice has none) and through the game's JSON. Answers nil when one of
-- them does not encode, with the failure in `problems`.
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local callGame = require("../libraries/callGame")
local deepCopy = require("../libraries/deepCopy")
local throughJson = require("./throughJson")

local function storedSamples(
    entry: SliceTypes.Entry,
    given: { unknown }?,
    json: TestingTypes.Json,
    problems: { string }
): { unknown }?
    local values: { unknown } = { entry.default }
    if entry.studio ~= nil then
        table.insert(values, entry.studio)
    end
    local samples: { unknown } = given or {}
    for _, sample in samples do
        table.insert(values, sample)
    end
    local stored: { unknown } = {}
    for position, value in values do
        local form: unknown = deepCopy(value)
        local encode = entry.serialize
        if encode ~= nil then
            local failure, encoded = callGame(true, encode, form)
            if failure ~= nil then
                table.insert(
                    problems,
                    `{entry.key}: the newest entry does not encode sample {position}: {failure.message}`
                )
                return nil
            end
            form = encoded
        end
        local back, refused = throughJson(json, form)
        if refused ~= nil then
            table.insert(problems, `{entry.key}: sample {position} does not go through JSON: {refused}`)
            return nil
        end
        stored[position] = back
    end
    return stored
end

return storedSamples
