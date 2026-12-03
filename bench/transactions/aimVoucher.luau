-- What a game does before it prompts a purchase that acts on a world: the world the purchase is
-- for goes into the buyer's record, and that record is saved. Starts a thread of the server and
-- returns what tells its outcome: nil while it runs (or for ever, if the server stopped), then the
-- outcome of the save, "NotOwned" when the buyer has no session here. Prompt only after "Saved".
local KuraTypes = require("../../src/KuraTypes")
local ShopTypes = require("./ShopTypes")
local TradeTypes = require("./TradeTypes")

local function aimVoucher(node: TradeTypes.Node, userId: number, worldId: string): () -> KuraTypes.SaveOutcome?
    local outcome: KuraTypes.SaveOutcome? = nil
    if node.server.status() == "running" then
        node.server.spawn(function()
            local core = node.base.core
            local session = node.base.sessions[userId]
            local args: ShopTypes.AimArgs = { world = worldId }
            if session == nil or not core.apply(userId, "Voucher.aim", args).ok then
                outcome = "NotOwned"
                return
            end
            outcome = core.save(session)
        end)
    end
    return function(): KuraTypes.SaveOutcome?
        return outcome
    end
end

return aimVoucher
