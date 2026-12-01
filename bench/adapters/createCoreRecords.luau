-- The records of a player beyond the profile (N7, N8) on the core, as the scenarios of the
-- capability `records` drive them: each record holds one counter in a slice of its kind, which
-- `edit` raises, and the calls answer "ok" or the core's reason.
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")

-- The one slice of a slot and of a member record.
type Counter = { count: number }

local function createCoreRecords(
    playerData: PlayerDataTypes.PlayerData,
    slotSlice: PlayerDataTypes.Slice<Counter>,
    memberSlice: PlayerDataTypes.Slice<Counter>
): GameTypes.RecordsPort
    local function idOf(userId: number, kind: GameTypes.RecordKindName, name: string): PlayerDataTypes.Id
        if kind == "slot" then
            return playerData.idOf({ kind = "slot", userId = userId, slot = name })
        end
        return playerData.idOf({ kind = "member", userId = userId, world = name })
    end

    local function answer<R>(result: PlayerDataTypes.Result<R>): string
        if result.ok then
            return "ok"
        end
        return result.reason
    end

    return {
        create = function(userId: number, kind: GameTypes.RecordKindName, name: string): string
            return answer(playerData.createRecordAsync(idOf(userId, kind, name)))
        end,
        delete = function(userId: number, kind: GameTypes.RecordKindName, name: string): string
            return answer(playerData.deleteRecordAsync(idOf(userId, kind, name)))
        end,
        open = function(userId: number, kind: GameTypes.RecordKindName, name: string): string
            local id = idOf(userId, kind, name)
            if playerData.sessionOf(id) ~= nil then
                return "ok"
            end
            return answer(playerData.loadAsync(id))
        end,
        close = function(userId: number, kind: GameTypes.RecordKindName, name: string): string
            local session = playerData.sessionOf(idOf(userId, kind, name))
            if session == nil then
                return "NotLoaded"
            end
            return playerData.releaseAsync(session)
        end,
        edit = function(userId: number, kind: GameTypes.RecordKindName, name: string): string
            local id = idOf(userId, kind, name)
            local function raise(data: Counter): Counter
                return { count = data.count + 1 }
            end
            if kind == "slot" then
                return answer(slotSlice.update(id, raise))
            end
            return answer(memberSlice.update(id, raise))
        end,
        list = function(userId: number, kind: GameTypes.RecordKindName): { string }
            local names: { string } = {}
            for _, listed in playerData.listRecords(userId) do
                local subject = listed.subject
                if listed.state ~= "ready" then
                    continue
                elseif kind == "slot" and subject.kind == "slot" then
                    table.insert(names, subject.slot)
                elseif kind == "member" and subject.kind == "member" then
                    table.insert(names, subject.world)
                end
            end
            return names
        end,
        openWorld = function(worldId: string): string
            if playerData.sessionOf(worldId) ~= nil then
                return "ok"
            end
            return answer(playerData.loadAsync(worldId))
        end,
    }
end

return createCoreRecords
