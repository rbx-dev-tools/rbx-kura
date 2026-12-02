local Audit = require("../../../../modules/audit")
local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createSink = require("./analyticsSink")
local withEngineGlobals = require("../withEngineGlobals")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a total that moved is logged as a source or a sink", function(expect)
        local world = Testing.createMemoryWorld()
        local logged: { string } = {}
        local roblox = {
            GetPlayerByUserId = function(_: unknown, _: number)
                return "the player"
            end,
            LogEconomyEvent = function(_: unknown, _: unknown, flow: string, currency: string, amount: number)
                table.insert(logged, `{flow} {amount} {currency}`)
            end,
        }
        -- AnalyticsService and Players of the engine, as a Roblox server's scripts reach them.
        local engine = {
            GetService = function(_: unknown, _: string)
                return roblox
            end,
        }
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local made: { sink: Audit.Sink? } = { sink = nil }
        withEngineGlobals(engine, { AnalyticsEconomyFlowType = { Source = "Source", Sink = "Sink" } }, function()
            made.sink = createSink(store)
        end)
        local sink = made.sink
        assert(sink ~= nil, "the sink is built over the engine")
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
