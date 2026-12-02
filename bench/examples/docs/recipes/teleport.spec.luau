local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local teleport = require("./teleport")

local USER = 1234567890
local PLACE = 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("the record is saved and released before the player is sent", function(expect)
        local world = Testing.createMemoryWorld()
        local a = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        a.slice({ key = "coins", default = { balance = 0 } })
        expect.truthy(a.loadAsync(USER).ok)
        local sent: { number } = {}
        local TeleportService = {
            TeleportAsync = function(_: unknown, placeId: number, players: { any })
                expect.equal(a.sessionOf(USER), nil, "released before the send")
                expect.equal(#players, 1)
                table.insert(sent, placeId)
            end,
        }
        local player = { UserId = USER, Parent = {} }
        expect.equal(teleport(a, TeleportService, player, PLACE), true)
        expect.equal(sent, { PLACE })

        local b = PlayerData.createPlayerData({ services = world.server("b"), game = "docs", dataVersion = 1 })
        b.slice({ key = "coins", default = { balance = 0 } })
        expect.truthy(b.loadAsync(USER).ok, "the destination finds the record free")
        expect.equal(world.failures, {})
    end)
end
