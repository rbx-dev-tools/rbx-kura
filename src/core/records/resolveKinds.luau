-- The kinds of records an instance declares (`Config.kinds`, N7), checked at creation: only
-- `slot` and `member`, each with whole bounds of at least one. Nil when none is declared; the
-- length of the store of a player's own records is checked with the other names, by
-- `checkDerivedNames` (design 29.3).
local NamingFormat = require("../naming/NamingFormat")
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local asTable = require("../../libraries/asTable")

local function bound(kind: string, field: string, value: unknown, default: number): number
    if value == nil then
        return default
    elseif type(value) ~= "number" or value % 1 ~= 0 or value < 1 then
        error(`kinds.{kind}.{field} must be a whole number of at least 1, got {tostring(value)}`, 0)
    end
    return value
end

local function fieldsOf(kind: string, value: unknown, allowed: string): { [unknown]: unknown }
    local fields = asTable(value)
    if fields == nil then
        error(`kinds.{kind} must be a table`, 0)
    end
    for name in fields do
        if name ~= allowed then
            error(`kinds.{kind}: "{tostring(name)}" is not an option; known here: {allowed}`, 0)
        end
    end
    return fields
end

local function resolveKinds(value: unknown): RecordsTypes.Kinds?
    if value == nil then
        return nil
    end
    local declared = asTable(value)
    if declared == nil then
        error("kinds must be a table of kinds of records", 0)
    end
    local kinds: RecordsTypes.Kinds = {}
    for name, rules in declared do
        if name == NamingFormat.SLOT_KIND then
            local fields = fieldsOf("slot", rules, "maxSlots")
            kinds.slot = { maxSlots = bound("slot", "maxSlots", fields.maxSlots, RecordsFormat.DEFAULT_MAX_SLOTS) }
        elseif name == NamingFormat.MEMBER_KIND then
            local fields = fieldsOf("member", rules, "maxRecords")
            kinds.member = {
                maxRecords = bound("member", "maxRecords", fields.maxRecords, RecordsFormat.DEFAULT_MAX_MEMBER_RECORDS),
            }
        else
            error(`kinds: "{tostring(name)}" is not a kind of record; known here: member, slot`, 0)
        end
    end
    if kinds.slot == nil and kinds.member == nil then
        return nil
    end
    return kinds
end

return resolveKinds
