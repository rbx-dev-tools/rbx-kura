local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local scenario: ScenarioTypes.Scenario = {
    name = "ordersWhilePlaying",
    summary = "Support gives coins to five players from a server of the game and from the order tool "
        .. "over Open Cloud while they play, change server and a server crashes, puts one player on "
        .. "hold and lifts it, and refunds a purchase twice: each order is applied once, no value "
        .. "leaves the record on hold, and the refund is taken back once.",
    proves = { "T3", "X4", "T6" },
    needs = { "orders", "refunds", "teleport" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        stage.server("C")
        -- Writes that land and raise, so a placement is sent again and a save is not sure.
        stage.world.faults.add({ kind = "committedError", op = "UpdateAsync", chance = 0.08 })
        joinMany(stage, "A", 1001, 4)
        joinMany(stage, "B", 1005, 1)
        local function via(): "server" | "cloud"
            return if stage.random.chance(0.5) then "cloud" else "server"
        end
        local function grant(userId: number)
            stage.tools.order(userId, "grant", via())
            stage.sleep(stage.random.range(0, 4))
        end

        stage.sleep(stage.random.range(10, 40))
        -- An order to a player who never played: a record that waits for them.
        grant(1006)
        for _ = 1, 4 do
            grant(stage.random.integer(1001, 1005))
        end

        -- A hold while the player plays and gives: value stops leaving until the lift.
        stage.tools.order(1003, "hold", via())
        grant(1003)
        stage.sleep(stage.random.range(20, 60))

        -- A player changes server with an order on its way.
        stage.platform.teleport(1001, "B")
        grant(1001)
        stage.sleep(stage.random.range(5, 20))

        -- A purchase, then its refund sent twice: one order.
        local purchase = stage.platform.purchase(1002)
        stage.sleep(stage.random.range(5, 20))
        if purchase ~= nil then
            stage.tools.refund(1002, purchase)
            stage.tools.refund(1002, purchase)
        end

        -- An order applied in memory on a server that then crashes before its save.
        grant(1004)
        stage.sleep(stage.random.range(8, 14))
        a.crash()
        for userId = 1001, 1005 do
            local where = stage.platform.whereIs(userId)
            if where == "A" then
                stage.platform.leave(userId, true)
                stage.platform.join(userId, "C")
            end
        end
        grant(1004)
        stage.sleep(stage.random.range(30, 90))

        stage.tools.order(1003, "lift", via())
        stage.sleep(stage.random.range(20, 40))
        stage.platform.join(1006, "C")
        grant(1006)
        stage.sleep(120)
    end,
}

return scenario
