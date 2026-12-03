-- One server's turn with the world, drawn from the seed: it may crash at any write of the records
-- (at once or a moment later), and some of its writes fail or answer Unknown; it holds the world
-- record, its players join, and the regions near them load. They play for PLAY_SECONDS (the game
-- commits every COMMIT_SECONDS), may all leave at once and come back, and the turn ends with a
-- shutdown or with everybody gone. Returns the minutes played. Yields.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local SimFormat = require("../sim/SimFormat")
local actMining = require("./actMining")

local RECORD_STORES = { MiningFormat.PLAYER_STORE, MiningFormat.WORLD_STORE, MiningFormat.REGION_STORE }
local FAULT_STORES =
    { MiningFormat.PLAYER_STORE, MiningFormat.WORLD_STORE, MiningFormat.REGION_STORE, MiningFormat.DECISION_STORE }

local function sortedPlayers(node: MiningTypes.Node): { number }
    local ids: { number } = {}
    for id in node.players do
        table.insert(ids, id)
    end
    table.sort(ids)
    return ids
end

local function playServer(stage: MiningTypes.Stage, index: number, writes: { [string]: number }): number
    local random = stage.random
    local world = stage.world
    local node = stage.node(`S{index}`)

    if random.chance(0.6) then
        local step = random.integer(1, 400)
        local lag = if random.chance(0.5) then 0 else random.range(0.05, 2)
        local seen = 0
        local stop: (() -> ())? = nil
        stop = world.watchCommits(function(commit: DataStoreTypes.Commit)
            if commit.writer ~= node.name or not table.find(RECORD_STORES, commit.store) then
                return
            end
            seen += 1
            if seen == step and stop ~= nil then
                stop()
                world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                    world.sleep(lag)
                    node.server.crash()
                end)
            end
        end)
    end
    for _ = 1, random.integer(1, 3) do
        world.faults.add({
            kind = if random.chance(0.5) then "committedError" else "error",
            op = "UpdateAsync",
            store = FAULT_STORES[random.integer(1, #FAULT_STORES)],
            server = node.name,
            chance = random.range(0.2, 0.6),
            count = random.integer(1, 4),
        })
    end

    local function arrive(users: { number })
        stage.holdWorld(node)
        for _, userId in users do
            stage.join(node, userId)
            node.positions[userId] = random.integer(1, MiningFormat.REGION_COUNT)
        end
        local waited = 0
        while stage.running(node) and waited < MiningFormat.LOAD_SECONDS do
            local all = node.world ~= nil
            for _, userId in users do
                all = all and node.players[userId] ~= nil
            end
            if all then
                break
            end
            stage.sleep(1)
            waited += 1
        end
        stage.sync(node)
    end

    arrive(MiningFormat.USERS)
    node.server.spawn(function()
        while true do
            node.server.sleep(MiningFormat.COMMIT_SECONDS)
            node.game.commit(nil)
        end
    end)
    local stopCount = world.watchCommits(function(commit: DataStoreTypes.Commit)
        if commit.writer == node.name then
            writes[commit.store] = (writes[commit.store] or 0) + 1
        end
    end)
    local everybodyLeaves: number? = if random.chance(0.5)
        then random.range(20, MiningFormat.PLAY_SECONDS - 25)
        else nil
    local away: { [number]: number } = {}
    local played = 0
    while played < MiningFormat.PLAY_SECONDS and stage.running(node) do
        stage.sleep(MiningFormat.TICK_SECONDS)
        played += MiningFormat.TICK_SECONDS
        for userId, at in table.clone(away) do
            if world.scheduler.now() >= at then
                away[userId] = nil
                stage.join(node, userId)
                node.positions[userId] = random.integer(1, MiningFormat.REGION_COUNT)
                stage.sync(node)
            end
        end
        for _ = 1, 2 do
            local present = sortedPlayers(node)
            if #present > 0 then
                actMining(stage, node, present[random.integer(1, #present)], away)
            end
        end
        if everybodyLeaves ~= nil and played >= everybodyLeaves then
            -- The last player leaves: their batches are committed, then every record is released.
            everybodyLeaves = nil
            stage.counters["play.everybodyLeft"] = (stage.counters["play.everybodyLeft"] or 0) + 1
            for _, userId in sortedPlayers(node) do
                stage.leave(node, userId)
            end
            stage.sync(node)
            stage.freeWorld(node)
            local gone = random.range(5, 15)
            stage.sleep(gone)
            played += gone
            local back: { number } = {}
            for _, userId in MiningFormat.USERS do
                if away[userId] == nil then
                    table.insert(back, userId)
                end
            end
            arrive(back)
        end
    end
    stopCount()

    if stage.running(node) then
        if random.chance(0.5) then
            stage.counters["play.shutdown"] = (stage.counters["play.shutdown"] or 0) + 1
            stage.shutdown(node)
            stage.sleep(35)
        else
            for _, userId in sortedPlayers(node) do
                stage.leave(node, userId)
            end
            stage.sync(node)
            stage.freeWorld(node)
            stage.sleep(MiningFormat.RELEASE_SECONDS)
        end
    else
        stage.counters["play.crash"] = (stage.counters["play.crash"] or 0) + 1
    end
    node.server.crash()
    return played / 60
end

return playServer
