-- The writes a minute of the pattern on one quiet server, by store (`lune run mining -- cost`):
-- `players` players stand in one region (the two regions near them are held, as the scenario's
-- NEAR says), each mines or places a block of it every second, and the game commits every
-- `commitSeconds`; with 0 nobody mines and the renewals alone write. The renewals of the owner's
-- layout (players 10 s, world 10 s, regions 30 s), no fault, MEASURE_SECONDS measured after the
-- loads.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local MiningFormat = require("./MiningFormat")
local SimFormat = require("../sim/SimFormat")
local createMiningStage = require("./createMiningStage")
local createWorld = require("../sim/createWorld")
local regionIdOf = require("./regionIdOf")

local MEASURE_SECONDS = 300

local function measureMiningCost(players: number, commitSeconds: number): { [string]: number }
    local world = createWorld(1)
    local stage = createMiningStage(world, "ours", table.clone(MiningFormat.LAYOUT_RENEWALS))
    local random = world.scenarioRandom
    local writes: { [string]: number } = {}
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        local node = stage.node("A")
        stage.holdWorld(node)
        local users: { number } = {}
        for index = 1, players do
            local userId = MiningFormat.USERS[index]
            table.insert(users, userId)
            stage.join(node, userId)
            node.positions[userId] = 1
        end
        stage.sleep(10)
        stage.sync(node)
        stage.sleep(10)
        if commitSeconds > 0 then
            node.server.spawn(function()
                while true do
                    node.server.sleep(commitSeconds)
                    node.game.commit(nil)
                end
            end)
        end
        local stop = world.watchCommits(function(commit: DataStoreTypes.Commit)
            if commit.writer == node.name then
                writes[commit.store] = (writes[commit.store] or 0) + 1
            end
        end)
        local regionId = regionIdOf(1)
        for _ = 1, MEASURE_SECONDS do
            stage.sleep(1)
            if commitSeconds > 0 then
                for _, userId in users do
                    local cell = random.integer(0, MiningFormat.CELLS - 1)
                    local block = node.game.blockAt(regionId, cell)
                    if block ~= nil and block ~= 0 then
                        node.game.mine(userId, regionId, cell)
                    elseif block == 0 then
                        local items = node.game.inventory(userId)
                        if #items > 0 then
                            node.game.place(userId, regionId, cell, items[random.integer(1, #items)])
                        end
                    end
                end
            end
        end
        stop()
        for _, server in world.servers do
            server.crash()
        end
    end)
    world.scheduler.run()
    local perMinute: { [string]: number } = {}
    for store, count in writes do
        perMinute[store] = count * 60 / MEASURE_SECONDS
    end
    return perMinute
end

return measureMiningCost
