-- The body of the soups (`soup`, `soupSwarm`): three servers and ten players for a hundred and ten
-- steps, each a roll of a hundred that crashes a server, freezes one, starts a short outage or
-- moves a player (joins, leaves noticed or not), by the shares of `plan`; then the rest of the
-- story. With the plan of `soup`, it draws exactly what `soup` drew before it was shared.
--
-- `names` receives the names of the three servers, "S1" to "S3"; a server that crashes is replaced
-- in its slot by a new one ("S4", ...). The caller keeps the table and can read in it, at any
-- instant, which server stands in a slot.
local ScenarioTypes = require("./ScenarioTypes")

local function runSoup(stage: ScenarioTypes.Stage, plan: ScenarioTypes.SoupPlan, names: { string })
    local random, platform = stage.random, stage.platform
    names[1], names[2], names[3] = "S1", "S2", "S3"
    local nextServer = 4
    for _, name in names do
        stage.server(name)
    end
    local lossChance = plan.lossChance
    if lossChance ~= nil then
        stage.world.messaging.setLossChance(lossChance)
    end
    local crashes = plan.crashRolls
    local freezes = crashes + plan.freezeRolls
    local outages = freezes + plan.outageRolls
    for _ = 1, 110 do
        local roll = random.integer(1, 100)
        local slot = random.integer(1, #names)
        local server = stage.world.findServer(names[slot])
        if roll <= crashes and server then
            server.crash()
            names[slot] = `S{nextServer}`
            nextServer += 1
            stage.server(names[slot])
        elseif roll <= freezes and server and server.status() == "running" then
            server.freeze()
            stage.sleep(random.range(10, 150))
            server.thaw()
        elseif roll <= outages then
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
end

return runSoup
