local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local clientDisplay = require("./clientDisplay")
local declareCoins = require("./coins")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the client is sent the value at the load, at each change and when it asks", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local sent: { number } = {}
        local asked: ((player: unknown) -> ())? = nil
        local player = { UserId = USER }
        local remote = {
            FireClient = function(_: unknown, _: unknown, balance: number)
                table.insert(sent, balance)
            end,
            OnServerEvent = {
                Connect = function(_: unknown, listener: (player: unknown) -> ())
                    asked = listener
                end,
            },
        }
        local services = {
            Players = {
                GetPlayerByUserId = function(_: unknown, _: number)
                    return player
                end,
            },
            ReplicatedStorage = { CoinsChanged = remote },
        }
        local game = {
            GetService = function(_: unknown, name: string): unknown
                return if name == "Players" then services.Players else services.ReplicatedStorage
            end,
        }
        clientDisplay(playerData, shared.coins, game)
        expect.truthy(playerData.loadAsync(USER).ok)
        playerData.apply(USER, shared.earn, 10)
        if asked ~= nil then
            asked(player)
        end
        expect.equal(sent, { 0, 10, 10 })
        expect.equal(world.failures, {})
    end)
end
