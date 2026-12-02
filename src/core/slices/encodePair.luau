-- The stored form of a live value of a slice in an older pair of versions (requirement S3, design
-- 30.5): the `down` of each step from the newest version back to `pair.version`, on a copy, then
-- the encode of serializer entry `pair.serializer` (none at 0), checked as a data store would take it.
-- Answers the stored form, or nil and why not: a `down` or an entry that raised or yielded (A12),
-- or a form a data store refuses. The caller then writes the newest pair, so a failing way back
-- never loses a save. Never raises.
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local deepCopy = require("../../libraries/deepCopy")
local stepName = require("./stepName")
local validateSerialized = require("./validateSerialized")

local function encodePair(
    entry: SliceTypes.Entry,
    value: unknown,
    pair: SliceTypes.Pair,
    detect: boolean
): (unknown, string?)
    local current: unknown = deepCopy(value)
    for version = #entry.migrations, pair.version + 1, -1 do
        local step = entry.migrations[version]
        local down = step.down
        if down == nil then
            return nil, `{stepName(entry.key, version, step.label)} has no way back`
        end
        local failure, older = callGame(detect, down, current)
        if failure ~= nil then
            return nil, `the way back of {stepName(entry.key, version, step.label)} failed: {failure.traceback}`
        end
        current = older
    end
    local serializer = entry.serializers[pair.serializer]
    if serializer ~= nil then
        local failure, encoded = callGame(detect, serializer.serialize, current)
        if failure ~= nil then
            return nil, `slice "{entry.key}" serializer {pair.serializer} failed to serialize: {failure.traceback}`
        end
        current = encoded
    end
    local problem = validateSerialized(current)
    if problem ~= nil then
        return nil,
            `slice "{entry.key}" in serializer {pair.serializer} at version {pair.version} has a stored form a data store refuses: {problem}`
    end
    return current, nil
end

return encodePair
