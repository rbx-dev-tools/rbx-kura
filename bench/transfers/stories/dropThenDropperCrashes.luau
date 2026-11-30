local TransferTypes = require("../TransferTypes")

local scenario: TransferTypes.Scenario = {
    name = "dropThenDropperCrashes",
    summary = "A drops items, B picks one up or not, and the server crashes at once or seconds later; both come back elsewhere.",
    proves = { "T1", "I1" },
    run = function(stage)
        local a = stage.node("A")
        local b = stage.node("B")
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
        -- Sometimes the items were never saved before the drop, sometimes they were.
        stage.sleep(stage.random.range(0, 14))
        for index = 1, 3 do
            stage.drop(a, 1001, items[index])
            stage.sleep(stage.random.range(0, 1))
        end
        -- The drops are saved or not when the pick-up comes, and the pick-up when the crash does.
        stage.sleep(stage.random.range(0, 12))
        if stage.random.chance(0.7) then
            stage.pickUp(a, 1002, items[1])
        end
        if stage.random.chance(0.3) then
            -- The dropper takes one back by picking it up themselves.
            stage.pickUp(a, 1001, items[2])
        end
        stage.sleep(stage.random.range(0, 12))
        a.server.crash()
        stage.join(b, 1001)
        stage.join(b, 1002)
        stage.sleep(stage.random.range(50, 80))
    end,
}

return scenario
