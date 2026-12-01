-- The order steps are kept and told in (requirement A5): every slice has its new value before
-- any listener of `changed` hears of one.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Coins = createCoinsGame.Coins

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a listener that changes a slice a later step also changed is not written over", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local playerData = game.playerData
        local told: { { new: number, old: number, held: number? } } = {}
        local answering = false
        playerData.changed(game.coins, function(_: PlayerDataTypes.Id, new: Coins, old: Coins, operation: string?)
            if operation == nil then
                -- The update this very listener makes.
                return
            end
            table.insert(told, { new = new.balance, old = old.balance, held = game.balance(USER) })
            if not answering then
                answering = true
                -- A bonus given on the first change the listener hears of.
                playerData.update(USER, game.coins, function(data: Coins): Coins?
                    return { balance = data.balance + 100 }
                end)
            end
        end)
        playerData.loadAsync(USER)
        local applied = playerData.applyAll({
            playerData.step(USER, game.earn, 5),
            playerData.step(USER, game.earn, 7),
        })
        expect.equal(applied.ok, true)
        expect.equal(game.balance(USER), 112, "the second step did not write over the listener's change")
        expect.equal(told, {
            { new = 5, old = 0, held = 12 },
            { new = 12, old = 5, held = 112 },
        }, "each change is told once, and the record already holds every step")
    end)
end
