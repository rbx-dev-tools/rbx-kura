-- Brings a mining run to rest: a fresh server loads every record the stores hold (players, the
-- world, the regions), which resolves a record that holds a pending transaction, and releases
-- them; again until no record is pending or held, or the rounds run out. The final state is what
-- the keys hold once everybody has come back once. Returns whether that state was reached.
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local WorldTypes = require("../sim/WorldTypes")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../modules/transactions/readZone")

local STORES = { MiningFormat.PLAYER_STORE, MiningFormat.WORLD_STORE, MiningFormat.REGION_STORE }

-- Whether no record is pending, and none is held.
local function quiet(world: WorldTypes.World): boolean
    for _, store in STORES do
        for _, key in world.backend.keys(store) do
            local record = readRecord((world.backend.read(store, key)))
            if record ~= nil then
                if
                    readZone(record.zones[TransactionFormat.ZONE]).pending ~= nil
                    or record.meta.owner.sessionId ~= nil
                then
                    return false
                end
            end
        end
    end
    return true
end

local function restMining(stage: MiningTypes.Stage): boolean
    local world = stage.world
    for round = 1, MiningFormat.REST_ROUNDS do
        local node = stage.node(`rest{round}`)
        local users: { number } = {}
        for _, key in world.backend.keys(MiningFormat.PLAYER_STORE) do
            local userId = tonumber(string.match(key, "^u(%d+)$"))
            if userId ~= nil then
                table.insert(users, userId)
                stage.join(node, userId)
            end
        end
        local hasWorld = #world.backend.keys(MiningFormat.WORLD_STORE) > 0
        if hasWorld then
            stage.holdWorld(node)
        end
        local regionIds: { string } = {}
        for _, key in world.backend.keys(MiningFormat.REGION_STORE) do
            local regionId = string.sub(key, 2)
            table.insert(regionIds, regionId)
            node.loading[regionId] = true
            node.server.spawn(function()
                local loaded = node.kit.regions.loadAsync(regionId)
                node.loading[regionId] = nil
                if loaded.ok then
                    node.regions[regionId] = loaded.value
                end
            end)
        end
        local waited = 0
        while waited < MiningFormat.LOAD_SECONDS do
            local all = not hasWorld or node.world ~= nil
            for _, userId in users do
                all = all and node.players[userId] ~= nil
            end
            for _, regionId in regionIds do
                all = all and node.regions[regionId] ~= nil
            end
            if all then
                break
            end
            stage.sleep(1)
            waited += 1
        end
        stage.sleep(5)
        for _, userId in users do
            stage.leave(node, userId)
        end
        -- No player stands anywhere: every region is released.
        stage.sync(node)
        stage.freeWorld(node)
        stage.sleep(MiningFormat.RELEASE_SECONDS)
        node.server.crash()
        if quiet(world) then
            return true
        end
    end
    return false
end

return restMining
