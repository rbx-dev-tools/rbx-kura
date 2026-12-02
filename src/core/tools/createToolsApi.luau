-- The calls of an instance for an admin command (requirements X2, X5, design 32.8), built once by
-- `createStore` over its context. `exportAsync(userId)` answers every record of a player,
-- read only (`exportPlayer`); `listVersionsAsync(id, fromMs?, toMs?)` the versions a record's key
-- keeps (`listVersions`); `restoreAsync(id, atMs, options?)` restores the version current at a
-- time through a quiet load and a release (`restoreRecord`).
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local exportPlayer = require("./exportPlayer")
local listVersions = require("./listVersions")
local restoreRecord = require("./restoreRecord")

local function createToolsApi(context: SessionTypes.Context): ToolTypes.ToolsApi
    return {
        exportAsync = function(userId: number): KuraTypes.Result<ToolTypes.PlayerExport>
            return exportPlayer(context, userId)
        end,
        listVersionsAsync = function(
            id: KuraTypes.Id,
            fromMs: number?,
            toMs: number?
        ): KuraTypes.Result<{ ToolTypes.RecordVersion }>
            return listVersions(context, id, fromMs, toMs)
        end,
        restoreAsync = function(
            id: KuraTypes.Id,
            atMs: number,
            options: ToolTypes.RestoreOptions?
        ): KuraTypes.Result<KuraTypes.SaveOutcome>
            return restoreRecord(context, id, atMs, options)
        end,
    }
end

return createToolsApi
