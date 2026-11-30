local TransferTypes = require("../TransferTypes")

local scenario: TransferTypes.Scenario = {
    name = "parkedCredit",
    summary = "A gift whose credit the target's server does not declare is parked there; the gifts and letters sent after it still arrive, in order.",
    proves = { "T3" },
    run = function(stage)
        local a = stage.node("A")
        -- B's build does not know the credit of a bonus.
        local b = stage.node("B", { knowsBonus = false })
        stage.join(a, 1001)
        stage.joined(a, 1001, 30)
        stage.mint(a, 1001, 500)
        if stage.random.chance(0.6) then
            stage.join(b, 1002)
        end
        stage.sleep(stage.random.range(11, 14))

        stage.letter(a, 1001, 1002)
        stage.bonus(a, 1001, 1002, stage.random.integer(1, 50))
        stage.gift(a, 1001, 1002, stage.random.integer(1, 50))
        stage.letter(a, 1001, 1002)
        stage.sleep(stage.random.range(5, 20))
        -- The target is loaded by the build that cannot apply the bonus, now if not before.
        stage.join(b, 1002)
        stage.joined(b, 1002, 60)
        stage.sleep(stage.random.range(20, 40))
        stage.bonus(a, 1001, 1002, stage.random.integer(1, 50))
        stage.gift(a, 1001, 1002, stage.random.integer(1, 50))
        stage.sleep(stage.random.range(20, 40))
        stage.leave(b, 1002)
        stage.leave(a, 1001)
        stage.sleep(30)
    end,
}

return scenario
