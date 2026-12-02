-- The modules of a server of the adapter with its modules (`playerdata-modules`), on top of the
-- core: the coins declared as a total, the audit when the bench listens to it, and the plug-in
-- `rateLimit` (E6) on the gifts and the chest deposits a player sends.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createCoreAudit = require("./createCoreAudit")
local createRateLimit = require("../../plugins/rateLimit/createRateLimit")

local function startCoreModules(
    playerData: PlayerDataTypes.PlayerData,
    gameSlice: PlayerDataTypes.Slice<GameTypes.GameData>,
    auditSink: ((event: AdapterTypes.AuditEvent) -> ())?
)
    -- Every server declares the total, the servers the bench boots at rest too: the inbox checks a
    -- credit against its debit on the totals the crediting server declares, so a server without
    -- it would see a credit that moved nothing.
    gameSlice.total("coins", function(data: GameTypes.GameData): number
        return data.coins
    end)
    if auditSink ~= nil then
        createCoreAudit(playerData, auditSink)
    end
    createRateLimit(playerData, { operations = CoreAdapterFormat.LIMITED_OPERATIONS })
end

return startCoreModules
