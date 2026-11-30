local ScenarioTypes = require("../ScenarioTypes")

local scenario: ScenarioTypes.Scenario = {
    name = "soup",
    summary = "Twenty minutes of everything at once on three servers and ten players: joins, "
        .. "leaves noticed or not, crashes, freezes, short outages and lost messages.",
    proves = { "P1", "P2", "T1", "I1", "E1", "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        local random, platform = stage.random, stage.platform
        local names = { "S1", "S2", "S3" }
        local nextServer = 4
        for _, name in names do
            stage.server(name)
        end
        stage.world.messaging.setLossChance(0.3)
        for _ = 1, 110 do
            local roll = random.integer(1, 100)
            local slot = random.integer(1, #names)
            local server = stage.world.findServer(names[slot])
            if roll <= 3 and server then
                server.crash()
                names[slot] = `S{nextServer}`
                nextServer += 1
                stage.server(names[slot])
            elseif roll <= 8 and server and server.status() == "running" then
                server.freeze()
                stage.sleep(random.range(10, 150))
                server.thaw()
            elseif roll <= 11 then
                local restore = stage.world.faults.add({ kind = "error", chance = 0.9 })
                stage.sleep(random.range(5, 60))
                restore()
            else
                local userId = random.integer(1001, 1010)
                local where = platform.whereIs(userId)
                if where == nil then
                    platform.join(userId, names[slot])
                else
                    local unnoticed = random.chance(0.25)
                    platform.leave(userId, unnoticed)
                    if random.chance(0.6) then
                        stage.sleep(random.range(0, 4))
                        platform.join(userId, names[random.integer(1, #names)])
                    end
                    if unnoticed then
                        stage.sleep(random.range(1, 90))
                        platform.notice(userId, where)
                    end
                end
            end
            stage.sleep(random.range(1, 15))
        end
        stage.sleep(700)
    end,
}

return scenario
