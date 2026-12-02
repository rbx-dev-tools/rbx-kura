-- The game pass of the test game on the core (capability `passes`, requirement T7): the game-pass
-- module with the platform's answer as its check, and the grant of a product under the purchase id
-- `GameFormat.PASS_PURCHASE` as the permanent good, granted only on a pass bought. Returns what the
-- game calls on PromptGamePassPurchaseFinished.
local CoreAdapterTypes = require("./CoreAdapterTypes")
local GameFormat = require("../game/GameFormat")
local GamePassTypes = require("../../src/modules/gamePasses/GamePassTypes")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local createGamePasses = require("../../src/modules/gamePasses/createGamePasses")

local PASS_NAME = "pass"

local function createCorePasses(
    playerData: PlayerDataTypes.PlayerData,
    operations: CoreAdapterTypes.CoreOperations,
    passCheck: (userId: number) -> GameTypes.PassOwnership
): (userId: number) -> ()
    local passes = createGamePasses(playerData, {
        passes = { [PASS_NAME] = GameFormat.PASS_ID },
        check = function(userId: number, _: number): GamePassTypes.Ownership
            local ownership = passCheck(userId)
            return { owned = ownership.owned, active = ownership.active }
        end,
    })
    passes.onOwned(PASS_NAME, operations.grantPurchase, function(_: number): GameTypes.OperationArgs
        return { id = GameFormat.PASS_PURCHASE }
    end)
    return function(userId: number)
        passes.refresh(userId)
    end
end

return createCorePasses
