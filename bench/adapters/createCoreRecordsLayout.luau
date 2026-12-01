-- Where the core keeps the records of a player beyond the profile (N7), and how its index and its
-- members read (N8): what the invariants of the capability `records` look at, at rest.
local AdapterTypes = require("./AdapterTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local RecordsFormat = require("../../src/core/records/RecordsFormat")
local asTable = require("../../src/libraries/asTable")
local idOf = require("../../src/core/naming/idOf")
local nameRecord = require("../../src/core/naming/nameRecord")
local parseOwnKey = require("../../src/core/naming/parseOwnKey")

-- The states of a zone of `meta` in a stored record, by key.
local function statesIn(stored: unknown, zone: string): { [unknown]: unknown }
    local record = asTable(stored)
    local meta = if record ~= nil then asTable(record.meta) else nil
    return (if meta ~= nil then asTable(meta[zone]) else nil) or {}
end

local function stateOf(entry: unknown): string
    local fields = asTable(entry)
    local state = if fields ~= nil then fields.state else nil
    return if type(state) == "string" then state else "?"
end

local function createCoreRecordsLayout(naming: NamingTypes.Context): AdapterTypes.RecordsLayout
    return {
        ownStore = function(userId: number): string
            return nameRecord(naming, idOf({ kind = "slot", userId = userId, slot = "x" }), false).store
        end,
        worldKey = function(worldId: string): string
            return nameRecord(naming, worldId, false).key
        end,
        worldOf = function(key: string): string?
            local subject = parseOwnKey(key, 0)
            return if subject ~= nil and subject.kind == "member" then subject.world else nil
        end,
        index = function(stored: unknown): { [string]: string }
            local index: { [string]: string } = {}
            for key, entry in statesIn(stored, RecordsFormat.INDEX_ZONE) do
                if type(key) == "string" then
                    index[key] = stateOf(entry)
                end
            end
            return index
        end,
        members = function(stored: unknown): { [number]: string }
            local members: { [number]: string } = {}
            for key, entry in statesIn(stored, RecordsFormat.MEMBERS_ZONE) do
                local userId = if type(key) == "string" then tonumber(key) else nil
                if userId ~= nil then
                    members[userId] = stateOf(entry)
                end
            end
            return members
        end,
    }
end

return createCoreRecordsLayout
