local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createTool = require("./supportTool")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a hold, its lift, and a refund of a purchase the record never granted", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData =
                PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
            local coins = playerData.slice<<{ balance: number }>>({ key = "coins", default = { balance = 0 } })
            return playerData, createTool(playerData, coins)
        end
        local game, _ = start("game")
        local _, tool = start("tool")
        expect.truthy(tool.hold(USER, "ticket-1", "chargeback").ok)
        expect.truthy(tool.refund(USER, "purchase-1", 100).ok)
        expect.equal(
            tool.review(USER),
            { "pending refund/purchase-1: apply by refunds", "pending ticket-1: hold by support" }
        )
        expect.truthy(game.loadAsync(USER).ok)
        expect.equal(game.canMoveValue(USER), false, "held")
        world.advance(11)
        expect.equal(tool.review(USER), { "held by ticket-1", "refused refund/purchase-1: NotGranted" })
        expect.truthy(tool.lift(USER, "ticket-2").ok)
        world.advance(11)
        expect.equal(game.canMoveValue(USER), true, "lifted")
        expect.equal(world.failures, {})
    end)
end
