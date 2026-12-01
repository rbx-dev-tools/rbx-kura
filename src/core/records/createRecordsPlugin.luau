-- The plug-in of the core that owns the index of a profile and the members of a world record
-- (N8, design 11.1, 29.3), registered when the game declares kinds of records. Both zones are
-- written only by the session that holds their record, so a save writes what memory holds. At
-- the load of a profile or of a world, what a creation or a deletion left under way is finished
-- in a task of its own (`completeIndex`, `completeMembers`), started once the load has ended:
-- the load is not delayed, and the completion finds the record held.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsFormat = require("./RecordsFormat")
local SessionTypes = require("../session/SessionTypes")
local completeIndex = require("./completeIndex")
local completeMembers = require("./completeMembers")
local kindOf = require("../naming/kindOf")
local readIndex = require("./readIndex")
local readMembers = require("./readMembers")

local function createRecordsPlugin(context: SessionTypes.Context): PlayerDataTypes.Plugin
    local function resolveOnLoad(handle: PlayerDataTypes.Session, seen: { [string]: unknown }): boolean
        local session = context.acquired[handle.sessionId]
        if session == nil then
            return true
        end
        local kind = kindOf(handle.id)
        if kind == "player" then
            local index = seen[RecordsFormat.INDEX_ZONE]
            for _, entry in readIndex(index) do
                if entry.state ~= "ready" then
                    context.services.tasks.delay(0, function()
                        completeIndex(context, session, index)
                    end)
                    break
                end
            end
        elseif kind == "world" then
            local members = seen[RecordsFormat.MEMBERS_ZONE]
            for _, entry in readMembers(members) do
                if entry.state == "creating" then
                    context.services.tasks.delay(0, function()
                        completeMembers(context, session, members)
                    end)
                    break
                end
            end
        end
        return true
    end

    return {
        name = RecordsFormat.PLUGIN_NAME,
        zones = { RecordsFormat.INDEX_ZONE, RecordsFormat.MEMBERS_ZONE },
        merge = function(_: string, _: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            -- Only the holder writes these zones: memory holds the last word.
            return memory
        end,
        resolveOnLoad = resolveOnLoad,
    }
end

return createRecordsPlugin
