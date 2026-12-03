local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local terrainRegions = require("./terrainRegions")
local worldLibrary = require("../worldLibrary")

local USER = 1234567890
local REGION = "w123-r12"
local CELL, ORE = 7, 101

-- A server with the player and the region loaded, and an ore at CELL saved in the region.
local function open(world: Testing.MemoryWorld, jobId: string)
    local game = terrainRegions(worldLibrary(world, jobId))
    assert(game.players.loadAsync(USER).ok, "the player loads")
    assert(game.openRegion(REGION), "the region loads")
    return game
end

-- Runs `body` in a thread of the server and lets the world run `seconds`.
local function inThread(world: Testing.MemoryWorld, jobId: string, seconds: number, body: () -> ())
    world.server(jobId).tasks.spawn(body)
    world.advance(seconds)
end

local function holds(game: typeof(open(Testing.createMemoryWorld(), "")), item: string): boolean
    local held = game.players.read(USER, game.bag)
    return held ~= nil and held.items[item] == true
end

-- Saves records the way their renewal does, in a thread of the server: `saveAsync` yields.
local function save(world: Testing.MemoryWorld, saves: { () -> string }): { string }
    local outcomes: { string } = {}
    world.server("server-a").tasks.spawn(function()
        for index, one in saves do
            outcomes[index] = one()
        end
    end)
    world.advance(3)
    return outcomes
end

-- What the next server finds once the crashed one's holds ran out.
-- The load waits for them, in a thread of the new server.
local function reopen(world: Testing.MemoryWorld)
    local game = terrainRegions(worldLibrary(world, "server-b"))
    local loaded: { boolean } = {}
    world.server("server-b").tasks.spawn(function()
        loaded = { game.players.loadAsync(USER).ok, game.openRegion(REGION) }
    end)
    world.advance(200)
    assert(loaded[1] and loaded[2], "the next server loads the player and the region")
    return game
end

return function(spec: SpecTypes.Spec)
    spec.test("a mined item is in no record until its commit, which moves block and item together", function(expect)
        local world = Testing.createMemoryWorld()
        local a = open(world, "server-a")
        expect.truthy(a.regions.apply(REGION, a.setBlocks, { { cell = CELL, from = 0, to = ORE } }).ok)
        expect.truthy(a.mine(USER, REGION, CELL), "mined")
        expect.equal(a.blockAt(REGION, CELL), 0, "the players see air")
        expect.equal(holds(a, tostring(ORE)), false, "the record of the player has no item yet")
        expect.equal(a.mine(USER, REGION, CELL), false, "air cannot be mined")

        local pending = a.commit(REGION)
        world.advance(5)
        expect.equal(if pending ~= nil then pending.status() else nil, "done")
        expect.equal(holds(a, tostring(ORE)), true, "the item is in the record")
        local held = a.regions.read(REGION, a.region)
        expect.equal(
            if held ~= nil then string.unpack("<I4", held.blocks, CELL * 4 + 1) else nil,
            0,
            "and the block is not"
        )

        expect.truthy(a.place(USER, REGION, 3, tostring(ORE)), "placed elsewhere")
        expect.equal(a.place(USER, REGION, 4, tostring(ORE)), false, "the same item cannot be placed twice")
        local placed = a.commit(REGION)
        world.advance(5)
        expect.equal(if placed ~= nil then placed.status() else nil, "done")
        expect.equal(holds(a, tostring(ORE)), false, "the item left the record")
        expect.equal(a.blockAt(REGION, 3), ORE, "for the terrain")
        expect.equal(world.failures, {})
    end)

    spec.test("a crash before the commit loses the mining and copies nothing, whatever was saved", function(expect)
        local world = Testing.createMemoryWorld()
        local a = open(world, "server-a")
        expect.truthy(a.regions.apply(REGION, a.setBlocks, { { cell = CELL, from = 0, to = ORE } }).ok)
        expect.truthy(a.mine(USER, REGION, CELL))
        -- Both stores save on their own renewal, in any order: neither holds the batch.
        local outcomes = save(world, {
            function(): string
                return a.players.saveAsync(USER)
            end,
            function(): string
                return a.regions.saveAsync(REGION)
            end,
        })
        expect.equal(outcomes, { "Saved", "Saved" })
        world.stop("server-a")

        local b = reopen(world)
        expect.equal(b.blockAt(REGION, CELL), ORE, "the block is back in the terrain")
        expect.equal(holds(b, tostring(ORE)), false, "and the item never existed")
        expect.equal(world.failures, {})
    end)

    spec.test("an item used at once is committed first, and the use acts on the record", function(expect)
        local world = Testing.createMemoryWorld()
        local a = open(world, "server-a")
        expect.truthy(a.regions.apply(REGION, a.setBlocks, { { cell = CELL, from = 0, to = ORE } }).ok)
        expect.truthy(a.mine(USER, REGION, CELL))
        local inRecord: boolean? = nil
        local used: boolean? = nil
        inThread(world, "server-a", 5, function()
            used = a.useAsync(USER, REGION, tostring(ORE), function(): boolean
                inRecord = holds(a, tostring(ORE))
                -- Crafting consumes it: an operation on the record of the player.
                return a.players.apply(USER, a.spend, { [tostring(ORE)] = true }).ok
            end)
        end)
        expect.equal({ inRecord, used }, { true, true }, "the commit landed before the use")
        expect.equal(
            save(world, {
                function(): string
                    return a.players.saveAsync(USER)
                end,
            }),
            { "Saved" }
        )
        world.stop("server-a")

        local b = reopen(world)
        expect.equal(b.blockAt(REGION, CELL), 0, "mined")
        expect.equal(holds(b, tostring(ORE)), false, "then crafted")
        expect.equal(world.failures, {})
    end)

    spec.test("the naive way, the item saved with the player and the block with the region, copies", function(expect)
        local world = Testing.createMemoryWorld()
        local a = open(world, "server-a")
        expect.truthy(a.regions.apply(REGION, a.setBlocks, { { cell = CELL, from = 0, to = ORE } }).ok)
        expect.equal(
            save(world, {
                function(): string
                    return a.regions.saveAsync(REGION)
                end,
            }),
            { "Saved" }
        )
        -- Two operations on two records, each saved when its own store renews.
        expect.truthy(a.regions.apply(REGION, a.setBlocks, { { cell = CELL, from = ORE, to = 0 } }).ok)
        expect.truthy(a.players.apply(USER, a.gain, { [tostring(ORE)] = true }).ok)
        expect.equal(
            save(world, {
                function(): string
                    return a.players.saveAsync(USER)
                end,
            }),
            { "Saved" }
        )
        world.stop("server-a")

        local b = reopen(world)
        expect.equal(b.blockAt(REGION, CELL), ORE, "the block is back")
        expect.equal(holds(b, tostring(ORE)), true, "and the item is there too: a copy")
    end)
end
