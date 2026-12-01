-- The calls bound to one player (requirement A24): each is the instance's call with the player's
-- user id, a step for another id is refused, and anything that is not a player raises.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Coins = { balance: number }

local USER_ID = 1234567890
local OTHER_ID = 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("forPlayer reads, applies, steps and waits on the player's own profile", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        local services = world.server("job-a")
        local player = playerData.forPlayer({ UserId = USER_ID, Name = "Builder" })
        expect.equal(player.userId, USER_ID)
        local waited: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        services.tasks.spawn(function()
            waited = player.waitForLoad(10)
        end)
        expect.equal(player.read(game.coins), nil, "not loaded yet")
        playerData.loadAsync(USER_ID)
        expect.truthy(waited ~= nil and waited.ok, "waitForLoad answered the load")

        local earned = player.apply(game.earn, 5)
        expect.truthy(earned.ok)
        local held = player.read(game.coins)
        expect.equal(if held then held.balance else nil, 5)
        local both = player.applyAll({
            player.step(game.earn, 2),
            player.edit(game.coins, function(data: Coins): Coins
                return { balance = data.balance + 1 }
            end),
        })
        expect.truthy(both.ok)
        expect.equal(game.balance(USER_ID), 8)

        playerData.loadAsync(OTHER_ID)
        local mixed = player.applyAll({ playerData.step(OTHER_ID, game.earn, 1) })
        expect.equal(if mixed.ok then "ok" else mixed.reason, "SeveralRecords", "a step for another id")
        expect.equal(game.balance(OTHER_ID), 0, "the other record is untouched")
    end)

    spec.test("forPlayer raises on what is not a player, naming what it got", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local number = expect.fails(function()
            game.playerData.forPlayer(USER_ID)
        end)
        expect.truthy(string.find(number, "got a number", 1, true) ~= nil, number)
        local text = expect.fails(function()
            game.playerData.forPlayer({ UserId = "1234567890" })
        end)
        expect.truthy(string.find(text, "its UserId is a string", 1, true) ~= nil, text)
    end)
end
