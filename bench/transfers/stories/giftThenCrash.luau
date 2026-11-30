local TransferTypes = require("../TransferTypes")

local scenario: TransferTypes.Scenario = {
    name = "giftThenCrash",
    summary = "A gives coins to B, on the same server or on another, B leaves, and A's server crashes within seconds.",
    proves = { "T1", "T3" },
    run = function(stage)
        local a = stage.node("A")
        local b = stage.node("B")
        -- B is on A's server (the credit goes to its memory) or on another (it goes to its key).
        local home = if stage.random.chance(0.5) then a else b
        stage.join(a, 1001)
        stage.join(home, 1002)
        stage.joined(a, 1001, 30)
        stage.joined(home, 1002, 30)
        stage.mint(a, 1001, 500)
        stage.sleep(stage.random.range(11, 25))
        for _ = 1, 3 do
            stage.gift(a, 1001, 1002, stage.random.integer(1, 50))
            stage.sleep(stage.random.range(0, 1.5))
        end
        if stage.random.chance(0.7) then
            stage.leave(home, 1002)
        end
        -- The crash falls before A's save, between the save and the deposit, or after both.
        stage.sleep(stage.random.range(0, 4))
        a.server.crash()
        stage.join(b, 1001)
        stage.sleep(stage.random.range(40, 80))
    end,
}

return scenario
