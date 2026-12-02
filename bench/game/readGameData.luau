-- Narrows a stored value of unknown shape to the data of the test game, or nil when it is not one.
-- Fields a library dropped or never wrote read as empty, so a half-written profile still checks.
local GameTypes = require("./GameTypes")
local asTable = require("../../src/libraries/asTable")

local function numbers(value: unknown): { [string]: number }
    local result: { [string]: number } = {}
    local fields: { [unknown]: unknown } = asTable(value) or {}
    for key, item in fields do
        if typeof(key) == "string" and typeof(item) == "number" then
            result[key] = item
        end
    end
    return result
end

local function flags(value: unknown): { [string]: boolean }
    local result: { [string]: boolean } = {}
    local fields: { [unknown]: unknown } = asTable(value) or {}
    for key, item in fields do
        if typeof(key) == "string" and item == true then
            result[key] = true
        end
    end
    return result
end

local function texts(value: unknown): { [string]: string }
    local result: { [string]: string } = {}
    local fields: { [unknown]: unknown } = asTable(value) or {}
    for key, item in fields do
        if typeof(key) == "string" and typeof(item) == "string" then
            result[key] = item
        end
    end
    return result
end

local function count(value: unknown): number
    return if typeof(value) == "number" then value else 0
end

local function readGameData(value: unknown): GameTypes.GameData?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    return {
        rev = count(fields.rev),
        earned = count(fields.earned),
        coins = count(fields.coins),
        items = flags(fields.items),
        ground = if fields.ground ~= nil then flags(fields.ground) else nil,
        sent = numbers(fields.sent),
        received = numbers(fields.received),
        deposits = numbers(fields.deposits),
        purchases = numbers(fields.purchases),
        refunds = numbers(fields.refunds),
        notes = texts(fields.notes),
        migrations = flags(fields.migrations),
        guild = if typeof(fields.guild) == "string" then fields.guild else nil,
    }
end

return readGameData
