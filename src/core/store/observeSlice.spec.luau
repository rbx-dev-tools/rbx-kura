-- Watching one slice in every record held (requirement A22): the records held when it starts, each
-- change, each record loaded later, and the function that stops it.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local FIRST = 1234567890
local SECOND = 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("observe gives the value held now, each change, and each record loaded later", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        playerData.loadAsync(FIRST)
        playerData.apply(FIRST, game.earn, 5)
        local seen: { { id: number | string, balance: number } } = {}
        local stop = game.coins.observe(function(id, value)
            table.insert(seen, { id = id, balance = value.balance })
        end)
        expect.equal(seen, { { id = FIRST, balance = 5 } }, "the record held when it starts")
        playerData.apply(FIRST, game.earn, 2)
        expect.equal(seen[2], { id = FIRST, balance = 7 }, "a change")
        playerData.loadAsync(SECOND)
        expect.equal(seen[3], { id = SECOND, balance = 0 }, "a record loaded later, with its value")
        game.coins.update(SECOND, function(data)
            return { balance = data.balance + 1 }
        end)
        expect.equal(seen[4], { id = SECOND, balance = 1 }, "a plain update")
        stop()
        playerData.apply(FIRST, game.earn, 1)
        local third = playerData.loadAsync(1234567892)
        expect.truthy(third.ok)
        expect.equal(#seen, 4, "nothing after it stopped")
    end)

    spec.test("a watcher that raises is reported and stops neither the change nor the others", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        playerData.loadAsync(FIRST)
        local calls = 0
        game.coins.observe(function()
            error("broken watcher", 0)
        end)
        game.coins.observe(function()
            calls += 1
        end)
        expect.equal(#world.failures, 1, "the first call is reported")
        expect.truthy(playerData.apply(FIRST, game.earn, 3).ok, "the change goes on")
        expect.equal(game.balance(FIRST), 3)
        expect.equal(calls, 2, "the other watcher is told")
    end)
end
