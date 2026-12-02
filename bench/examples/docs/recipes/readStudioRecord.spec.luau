local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local readStudioRecord = require("./readStudioRecord")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the script reads the very key a Studio server writes", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        services.server.isStudio = true
        local playerData = PlayerData.createPlayerData({ services = services, game = "mygame", dataVersion = 1 })
        declareCoins(playerData)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.equal(playerData.saveAsync(USER), "Saved")

        local read: { unknown } = {}
        local ids: { number } = {}
        local game = {
            SetUniverseId = function(_: unknown, id: number)
                table.insert(ids, id)
            end,
            SetPlaceId = function(_: unknown, id: number)
                table.insert(ids, id)
            end,
            GetService = function(_: unknown, _: string)
                return {
                    GetDataStore = function(_: unknown, store: string)
                        return {
                            GetAsync = function(_: unknown, key: string)
                                return world.stored(store, key)
                            end,
                        }
                    end,
                    JSONEncode = function(_: unknown, record: unknown): string
                        table.insert(read, record)
                        return "json"
                    end,
                }
            end,
        }
        readStudioRecord(game)
        expect.equal(#ids, 2)
        expect.truthy(read[1], "the record was found under that name")
    end)
end
