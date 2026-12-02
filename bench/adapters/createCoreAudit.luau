-- The audit module of the core (design 11.5) on a server of the adapter with its modules
-- (capability `audit`): the game's slice declares its coins as a total, and every event of a batch
-- reaches the bench as the coins one operation moved for one player. Batches are handed over every
-- second, so a run ends with almost nothing waiting; what a crash loses, the audit loses too.
local AdapterTypes = require("./AdapterTypes")
local AuditTypes = require("../../src/modules/audit/AuditTypes")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createAudit = require("../../src/modules/audit/createAudit")

local function createCoreAudit(
    playerData: PlayerDataTypes.PlayerData,
    gameSlice: PlayerDataTypes.Slice<GameTypes.GameData>,
    report: (event: AdapterTypes.AuditEvent) -> ()
): AuditTypes.Audit
    gameSlice.total("coins", function(data: GameTypes.GameData): number
        return data.coins
    end)
    return createAudit(playerData, {
        send = function(batch: AuditTypes.Batch)
            for _, event in batch.events do
                if type(event.id) == "number" then
                    -- An operation is named `<slice>.<name>` or `<name>`: the bench knows the name.
                    local name = string.match(event.operation, "([^%.]+)$") or event.operation
                    report({ userId = event.id, operation = name, coins = event.deltas.coins or 0 })
                end
            end
        end,
    }, { flushSeconds = 1 })
end

return createCoreAudit
