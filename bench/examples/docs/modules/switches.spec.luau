local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareSwitches = require("./switches")
local switchTool = require("./switchTool")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the tool closes the shop, and the server reads it", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        services.server.isStudio = true
        local playerData = PlayerData.createPlayerData({ services = services, game = "mygame", dataVersion = 1 })
        local game = declareSwitches(playerData, services)
        local receipts = PlayerData.createReceipts(playerData)
        receipts.handleWith(501, function(_): boolean
            return true
        end)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.truthy(game.switches.get("shop"), "the default, while the key holds nothing")
        expect.equal(game.coinsPerRound(), 10)

        local written: string? = nil
        switchTool({
            GetService = function(_: unknown, _: string)
                return {
                    GetDataStore = function(_: unknown, store: string)
                        return {
                            SetAsync = function(_: unknown, key: string, value: unknown)
                                written = `{store}/{key}`
                                world.put(store, key, value)
                            end,
                        }
                    end,
                }
            end,
        })
        expect.equal(written, "mygame.switches.studio.v1/switches")
        world.advance(31)
        expect.equal(game.switches.get("shop"), false)
        expect.equal(receipts.process({ PurchaseId = "p1", PlayerId = USER, ProductId = 501 }), "NotProcessedYet")
        expect.truthy(game.switches.get("gifts"))
        expect.equal(world.failures, {})
    end)

    spec.test("a channel the defaults leave out is closed", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local playerData = PlayerData.createPlayerData({ services = services, game = "mygame", dataVersion = 1 })
        local game = declareSwitches(playerData, services)
        expect.equal(game.switches.get("deposits"), false)
        game.switches.stop()
    end)
end
