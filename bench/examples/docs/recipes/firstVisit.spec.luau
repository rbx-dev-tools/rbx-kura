local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local firstVisit = require("./firstVisit")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the welcome comes on the first visit only, and info counts the visits", function(expect)
        local world = Testing.createMemoryWorld()
        local welcomed: { number } = {}
        local function visit(jobId: string): PlayerData.PlayerData
            local playerData =
                PlayerData.createPlayerData({ services = world.server(jobId), game = "docs", dataVersion = 1 })
            declareCoins(playerData)
            firstVisit(playerData, function(userId: number, _visits: number)
                table.insert(welcomed, userId)
            end)
            expect.truthy(playerData.loadAsync(USER).ok)
            return playerData
        end
        local first = visit("a")
        local session = first.sessionOf(USER)
        expect.truthy(session ~= nil and first.releaseAsync(session) == "Saved")
        local second = visit("b")
        expect.equal(welcomed, { USER })
        local info = second.info(USER)
        expect.equal(if info then info.sessions else nil, 2)
        expect.equal(world.failures, {})
    end)
end
