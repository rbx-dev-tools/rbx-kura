-- What the checker needs to know of the raw player data of a stored record, beyond its values:
-- whether a build could read it, the slices in it that the test game does not declare, and the
-- migrations a game that migrates by hand ran on it. An adapter calls it from `readStored`.
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local asTable = require("../../src/libraries/asTable")
local createTemplate = require("./createTemplate")
local validateGameData = require("./validateGameData")

type Inspection = GameTypes.Inspection

local function inspectGameData(raw: unknown): Inspection
    local fields = asTable(raw)
    local inspection: Inspection = { corrupt = false, unknown = {}, migrations = {} }
    if fields == nil then
        return inspection
    end
    inspection.corrupt = not validateGameData(raw)
    local declared: { [unknown]: unknown } = asTable(createTemplate()) or {}
    for _, name in GameFormat.OPTIONAL_LISTS do
        declared[name] = true
    end
    for _, name in GameFormat.OPTIONAL_FIELDS do
        declared[name] = true
    end
    for name in fields do
        if typeof(name) == "string" and declared[name] == nil then
            table.insert(inspection.unknown, name)
        end
    end
    table.sort(inspection.unknown)
    local ran: { [unknown]: unknown } = asTable(fields.migrations) or {}
    for name, done in ran do
        if typeof(name) == "string" and done == true then
            table.insert(inspection.migrations, name)
        end
    end
    table.sort(inspection.migrations)
    return inspection
end

return inspectGameData
