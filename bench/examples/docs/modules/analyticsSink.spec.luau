local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createSink = require("./analyticsSink")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a total that moved is logged as a source or a sink", function(expect)
        local world = Testing.createMemoryWorld()
        local logged: { string } = {}
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    GetPlayerByUserId = function(_: unknown, _: number)
                        return "the player"
                    end,
                    LogEconomyEvent = function(_: unknown, _: unknown, flow: string, currency: string, amount: number)
                        table.insert(logged, `{flow} {amount} {currency}`)
                    end,
                }
            end,
        }
        local enum = { AnalyticsEconomyFlowType = { Source = "Source", Sink = "Sink" } }
        local sink = createSink(world.server("a"), game, enum)
        sink.send({
            server = "a",
            build = "test",
            sequence = 1,
            dropped = 0,
            events = {
                {
                    operation = "Coins.spend",
                    id = USER,
                    record = "player/u1234567890",
                    deltas = { coins = -5, xp = 1 },
                    balances = { coins = 10, xp = 1 },
                    uniquesIn = {},
                    uniquesOut = {},
                    build = "test",
                    server = "a",
                    at = 0,
                },
            },
        })
        expect.equal(logged, { "Sink 5 Coins" })
    end)
end
