-- The calls of an instance for an admin command (requirements X2, X5, design 32.8), built once by
-- `createPlayerData` over its context. `exportAsync(userId)` answers every record of a player,
-- read only (`exportPlayer`).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local exportPlayer = require("./exportPlayer")

local function createToolsApi(context: SessionTypes.Context): ToolTypes.ToolsApi
    return {
        exportAsync = function(userId: number): PlayerDataTypes.Result<ToolTypes.PlayerExport>
            return exportPlayer(context, userId)
        end,
    }
end

return createToolsApi
