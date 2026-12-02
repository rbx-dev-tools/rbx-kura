-- The calls of an instance for an admin command (requirements X2, X5, design 32.8), built once by
-- `createPlayerData` over its context. `exportAsync(userId)` answers every record of a player,
-- read only (`exportPlayer`); `listVersionsAsync(id, fromMs?, toMs?)` the versions a record's key
-- keeps (`listVersions`); `restoreAsync(id, atMs, options?)` restores the version current at a
-- time through a quiet load and a release (`restoreRecord`).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local exportPlayer = require("./exportPlayer")
local listVersions = require("./listVersions")
local restoreRecord = require("./restoreRecord")

local function createToolsApi(context: SessionTypes.Context): ToolTypes.ToolsApi
    return {
        exportAsync = function(userId: number): PlayerDataTypes.Result<ToolTypes.PlayerExport>
            return exportPlayer(context, userId)
        end,
        listVersionsAsync = function(
            id: PlayerDataTypes.Id,
            fromMs: number?,
            toMs: number?
        ): PlayerDataTypes.Result<{ ToolTypes.RecordVersion }>
            return listVersions(context, id, fromMs, toMs)
        end,
        restoreAsync = function(
            id: PlayerDataTypes.Id,
            atMs: number,
            options: ToolTypes.RestoreOptions?
        ): PlayerDataTypes.Result<PlayerDataTypes.SaveOutcome>
            return restoreRecord(context, id, atMs, options)
        end,
    }
end

return createToolsApi
