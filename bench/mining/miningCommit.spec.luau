-- The mining scenario (`docs/guides/recipes.md`, "Terrain as records"): a few seeds of the pattern
-- pass and the naive pattern is caught (the 40-seed sweep is `lune run mining -- sweep`), and the
-- hard part played step by step: an item mined and not committed is in no save of the player's
-- record, a use of it commits first, and a crash after that keeps every block in one place.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local SimFormat = require("../sim/SimFormat")
local SpecTypes = require("../spec/SpecTypes")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local checkMining = require("./checkMining")
local createMiningStage = require("./createMiningStage")
local createWorld = require("../sim/createWorld")
local readRecord = require("../../src/core/record/readRecord")
local regionIdOf = require("./regionIdOf")
local restMining = require("./restMining")
local runMiningScenario = require("./runMiningScenario")
local safeRun = require("../../src/libraries/safeRun")

local USER = MiningFormat.USERS[1]
-- Seeds whose naive run breaks the rule, for the spec to replay quickly.
local NAIVE_CAUGHT = { 1, 2 }

local function idsOf(violations: { MiningTypes.Violation }): { string }
    local found: { string } = {}
    for _, violation in violations do
        table.insert(found, `{violation.id}: {violation.rule}; {violation.detail}`)
    end
    return found
end

-- Whether the stored record of the player (no server, no cache) holds `item` in its bag.
local function storedHolds(world: WorldTypes.World, item: string): boolean
    local record = readRecord((world.backend.read(MiningFormat.PLAYER_STORE, `u{USER}`)))
    local bag = if record ~= nil then asTable(record.data.bag) else nil
    local blocks = if bag ~= nil then asTable(bag.blocks) else nil
    return blocks ~= nil and blocks[item] == true
end

return function(spec: SpecTypes.Spec)
    spec.test("the pattern passes on its first seeds, with every renewal layout drawn", function(expect)
        for seed = 1, 3 do
            local result = runMiningScenario("ours", seed)
            expect.equal(idsOf(result.violations), {}, `seed {seed}`)
            expect.truthy((result.counters["act.mine"] or 0) > 0, `seed {seed} mined`)
        end
    end)

    spec.test("the naive pattern, each record saved by its own renewal, is caught", function(expect)
        for _, seed in NAIVE_CAUGHT do
            local result = runMiningScenario("naive", seed)
            local copies = 0
            for _, violation in result.violations do
                if violation.id == "T2" then
                    copies += 1
                end
            end
            expect.truthy(copies > 0, `seed {seed}: a block both in its region and an item, or in neither`)
        end
    end)

    spec.test(
        "a mined item is in no save until its commit; a use commits first; a crash keeps one copy",
        function(expect)
            local world = createWorld(1)
            local stage = createMiningStage(world, "ours", table.clone(MiningFormat.LAYOUT_RENEWALS))
            local regionId = regionIdOf(1)
            local savedBefore: boolean? = nil
            local seenBefore: boolean? = nil
            local used: boolean? = nil
            local savedAfter: boolean? = nil
            local rested = false
            local block = 0
            world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                local thrown = safeRun(function()
                    local node = stage.node("A")
                    stage.holdWorld(node)
                    stage.join(node, USER)
                    node.positions[USER] = 1
                    stage.sleep(5)
                    stage.sync(node)
                    stage.sleep(5)
                    local game = node.game
                    for cell = 0, MiningFormat.CELLS - 1 do
                        local found = game.blockAt(regionId, cell)
                        if block == 0 and found ~= nil and found ~= 0 and game.mine(USER, regionId, cell) then
                            block = found
                        end
                    end
                    local item = tostring(block)
                    seenBefore = table.find(game.inventory(USER), item) ~= nil
                    -- The player's record saves, as at a renewal: the batch is not in it.
                    node.server.spawn(function()
                        node.kit.players.saveAsync(USER)
                    end)
                    stage.sleep(3)
                    savedBefore = storedHolds(world, item)
                    -- Put in the chest at once: the commit runs first, then the trade.
                    node.server.spawn(function()
                        used = game.use(USER, item, "chest", nil)
                    end)
                    stage.sleep(10)
                    savedAfter = storedHolds(world, item)
                    -- The server crashes right after a write of the regions' store.
                    local stop: (() -> ())? = nil
                    stop = world.watchCommits(function(commit: DataStoreTypes.Commit)
                        if commit.store == MiningFormat.REGION_STORE and stop ~= nil then
                            stop()
                            node.server.crash()
                        end
                    end)
                    node.server.spawn(function()
                        node.kit.regions.saveAsync(regionId)
                    end)
                    stage.sleep(5)
                    rested = restMining(stage)
                end)
                for _, server in world.servers do
                    server.crash()
                end
                expect.equal(thrown and thrown.traceback, nil, "the story ran")
            end)
            world.scheduler.run()
            expect.truthy(block ~= 0, "a block was mined")
            expect.equal(seenBefore, true, "the player sees the item at once")
            expect.equal(savedBefore, false, "no save holds it before its commit")
            expect.equal(used, true, "put in the chest at once")
            expect.equal(savedAfter, false, "it left the bag for the chest, through the commit")
            expect.truthy(rested, "the run came to rest")
            local violations: { MiningTypes.Violation } = {}
            checkMining(world, violations)
            expect.equal(idsOf(violations), {}, "every block in exactly one place")
            local failures: { string } = {}
            for _, failure in world.scheduler.failures do
                table.insert(failures, failure.message)
            end
            expect.equal(failures, {})
        end
    )
end
