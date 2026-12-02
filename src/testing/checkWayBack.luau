-- The way back of the two-step deployment (requirement S3, design 30.5, 33.2), for
-- `checkMigrations`: a value of a slice that a load gave is written in each older pair a build
-- wrote, as a save with `rollout = "twoStep"` writes it (the `down` of the steps above that pair,
-- then that pair's serializer entry, `encodePair`), goes through the game's JSON, and is loaded again
-- from that pair by the library's own `prepareLoad`: it must come back the same. A pair this build
-- cannot write (below a step with no `down`, or the newest pair itself) is skipped: a save never
-- writes it. Each failure goes to `problems`, after `where`.
local NamingTypes = require("../core/naming/NamingTypes")
local RecordFormat = require("../core/record/RecordFormat")
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local decodeSnapshot = require("./decodeSnapshot")
local describeDifference = require("./describeDifference")
local encodePair = require("../core/slices/encodePair")
local prepareLoad = require("../core/slices/prepareLoad")
local throughJson = require("./throughJson")

local function checkWayBack(
    registry: SliceTypes.Registry,
    entry: SliceTypes.Entry,
    value: unknown,
    older: { SliceTypes.Pair },
    kind: NamingTypes.RecordKind,
    json: TestingTypes.Json,
    where: string,
    problems: { string }
)
    local key = entry.key
    local newestSerializer, newestVersion = #entry.serializers, #entry.migrations
    for _, pair in older do
        local writable = pair.serializer <= newestSerializer
            and pair.version <= newestVersion
            and not (pair.serializer == newestSerializer and pair.version == newestVersion)
        for version = pair.version + 1, newestVersion do
            writable = writable and entry.migrations[version].down ~= nil
        end
        if not writable then
            continue
        end
        local named = `serializer {pair.serializer} version {pair.version}`
        local stored, failed = encodePair(entry, value, pair, true)
        if failed ~= nil then
            table.insert(problems, `{where}: slice {key} cannot be written back in {named}: {failed}`)
            continue
        end
        local back, refused = throughJson(json, stored)
        if refused ~= nil then
            table.insert(problems, `{where}: slice {key} in {named} does not go through JSON: {refused}`)
            continue
        end
        local prepared = prepareLoad(registry, {
            format = RecordFormat.FORMAT,
            data = { [key] = decodeSnapshot(back) },
            meta = {
                owner = { epoch = 1, renewCount = 0 },
                versions = { [key] = pair.version },
                serializers = { [key] = pair.serializer },
            },
            zones = {},
        }, false, kind)
        if not prepared.ok then
            table.insert(
                problems,
                `{where}: slice {key} written back in {named} is refused at the load ({prepared.reason}): {prepared.detail or ""}`
            )
            continue
        end
        local difference = describeDifference(value, prepared.data[key])
        if difference ~= nil then
            table.insert(problems, `{where}: slice {key} does not come back from {named}, {difference}`)
        end
    end
end

return checkWayBack
