-- The scenario that purges under load (design 11.3, "Bounded memory"): twelve players on three
-- servers give coins and letters to each other, so each record has many partners and forgets
-- them all the time (`sentKept` 2, a window of 300 seconds in place of 30 days), while deposits
-- fail, land and raise, or wait, and one server crashes. T1 and T3 are judged on the keys at rest:
-- no gift lost, none credited twice.
--
-- `bite` breaks the purge on purpose, from the bench, for the specs that show the checker catches
-- it: "early" forgets a source as soon as the key holds its number (a window of 0), so a transfer
-- still on its way meets a floor above it; "noFloor" also never writes the floor, so a deposit
-- tried again after its source was forgotten is credited a second time.
local KuraTypes = require("../../src/KuraTypes")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")

local PLAYERS = { 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008, 1009, 1010, 1011, 1012 }
local RUN_SECONDS = 900
local WINDOW_SECONDS = 300

local function createPurgeStory(bite: TransferTypes.PurgeBite): TransferTypes.Scenario
    return {
        name = if bite == "none" then "purgeUnderLoad" else `purgeUnderLoad.{bite}`,
        summary = "Twelve players on three servers give to each other for fifteen minutes, each record forgetting partners behind its floors (a window of 300 s), while deposits fail, land and raise, or wait 8 s, and one server crashes.",
        proves = { "T1", "T3" },
        limits = { sentKept = 2, appliedKeepSeconds = if bite == "none" then WINDOW_SECONDS else 0 },
        run = function(stage)
            local world, random = stage.world, stage.random
            local nodes: { TransferTypes.Node } = { stage.node("A"), stage.node("B"), stage.node("C") }
            if bite == "noFloor" then
                for _, node in nodes do
                    local host = node.core.host
                    local setZone = host.setZone
                    host.setZone = function(session: KuraTypes.Session, zone: string, value: unknown)
                        if zone ~= "appliedFloor" then
                            setZone(session, zone, value)
                        end
                    end
                end
            end
            local home: { [number]: TransferTypes.Node } = {}
            for _, userId in PLAYERS do
                home[userId] = nodes[random.integer(1, #nodes)]
                stage.join(home[userId], userId)
            end
            stage.sleep(5)
            for _, userId in PLAYERS do
                stage.joined(home[userId], userId, 30)
                stage.mint(home[userId], userId, 1000)
            end

            local store = TransferFormat.PLAYER_STORE
            local heals = {
                world.faults.add({ kind = "error", op = "UpdateAsync", store = store, chance = 0.08 }),
                world.faults.add({ kind = "committedError", op = "UpdateAsync", store = store, chance = 0.05 }),
                world.faults.add({ kind = "delay", op = "UpdateAsync", store = store, chance = 0.15, seconds = 8 }),
            }
            local crashAt = random.range(150, 400)
            local started = world.scheduler.now()
            while world.scheduler.now() - started < RUN_SECONDS do
                stage.sleep(random.range(0.2, 1.5))
                if world.scheduler.now() - started >= crashAt then
                    crashAt = math.huge
                    nodes[random.integer(1, #nodes)].server.crash()
                end
                local userId = PLAYERS[random.integer(1, #PLAYERS)]
                local node = home[userId]
                local other = PLAYERS[random.integer(1, #PLAYERS)]
                local draw = random.next()
                if node.server.status() ~= "running" or draw < 0.04 then
                    stage.leave(node, userId)
                    local running: { number } = {}
                    for index, candidate in nodes do
                        if candidate.server.status() == "running" then
                            running[#running + 1] = index
                        end
                    end
                    home[userId] = nodes[running[random.integer(1, #running)]]
                    stage.join(home[userId], userId)
                elseif other ~= userId and draw < 0.8 then
                    stage.gift(node, userId, other, random.integer(1, 20))
                elseif other ~= userId then
                    stage.letter(node, userId, other)
                end
            end
            for _, heal in heals do
                heal()
            end
            stage.sleep(20)
        end,
    }
end

return createPurgeStory
