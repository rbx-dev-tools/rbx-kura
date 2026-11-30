local TransferTypes = require("../TransferTypes")

local scenario: TransferTypes.Scenario = {
    name = "dropReturns",
    summary = "Dropped items nobody takes go back to their owner: after the delay, and when the owner leaves and returns; a pick-up that comes after the owner left is refused.",
    proves = { "T1", "I1" },
    run = function(stage)
        local a = stage.node("A", { returnSeconds = 20 })
        local b = stage.node("B", { returnSeconds = 20 })
        stage.join(a, 1001)
        stage.join(a, 1002)
        stage.joined(a, 1001, 30)
        stage.joined(a, 1002, 30)
        local items: { string } = {}
        for _ = 1, 4 do
            local item = stage.mintItem(a, 1001)
            if item ~= nil then
                table.insert(items, item)
            end
        end
        stage.sleep(stage.random.range(11, 14))

        -- The first lies there until the delay gives it back.
        stage.drop(a, 1001, items[1])
        stage.sleep(stage.random.range(22, 30))
        -- The second and third are on the ground when the owner leaves; the picker comes too late.
        stage.drop(a, 1001, items[2])
        stage.drop(a, 1001, items[3])
        stage.sleep(stage.random.range(0, 12))
        stage.leave(a, 1001)
        stage.sleep(stage.random.range(0, 3))
        stage.pickUp(a, 1002, items[2])
        stage.sleep(stage.random.range(2, 10))
        -- The owner returns on another server and has everything.
        stage.join(b, 1001)
        stage.joined(b, 1001, 60)
        stage.sleep(stage.random.range(11, 14))
        -- The fourth is dropped there and picked up by a player who then arrives.
        stage.drop(b, 1001, items[4])
        stage.leave(a, 1002)
        stage.sleep(stage.random.range(1, 4))
        stage.join(b, 1002)
        if stage.joined(b, 1002, 60) then
            stage.pickUp(b, 1002, items[4])
        end
        stage.sleep(stage.random.range(15, 40))
    end,
}

return scenario
