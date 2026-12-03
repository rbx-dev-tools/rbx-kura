-- A record that belongs to no player (requirement T4, docs/guides/reading-data.md, "Records that
-- are not players"): a world, in a store of its own, held by a server with no player on it. Its id
-- is a string; nothing of the path from the load to the release asks for a player, a user id or
-- the players port, and its key carries no user id (an erasure request names no world).
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("./createStore")

local WORLD_ID = "w-1234"
local RENEW_SECONDS = 30

type Terrain = { ticks: number, regions: { string }, holdToken: string? }

type WorldGame = {
    store: KuraTypes.Store,
    terrain: KuraTypes.Slice<Terrain>,
    tick: KuraTypes.Operation<number, number, Terrain>,
    ticks: () -> number?,
    -- Its services: asking the world for them again would bind its close anew.
    services: ServiceTypes.Services,
}

-- The worlds store of one server: its own name, one slice, one operation.
local function createWorldGame(world: TestingTypes.MemoryWorld, jobId: string): WorldGame
    local services = world.server(jobId)
    local store = createStore({ services = services, storeName = "worlds", renewSeconds = RENEW_SECONDS })
    local terrain = store.slice<<Terrain>>({ key = "terrain", default = { ticks = 0, regions = {}, holdToken = nil } })
    local tick = terrain.operation({
        name = "Terrain.tick",
        run = function(data, amount: number): (Terrain?, number)
            return { ticks = data.ticks + amount, regions = data.regions, holdToken = data.holdToken },
                data.ticks + amount
        end,
    })
    return {
        store = store,
        services = services,
        terrain = terrain,
        tick = tick,
        ticks = function(): number?
            local held = store.read(WORLD_ID, terrain)
            return if held ~= nil then held.ticks else nil
        end,
    }
end

-- The ticks a fresh view reads from the key, from a server that holds nothing.
local function viewTicks(world: TestingTypes.MemoryWorld, jobId: string): (number?, boolean)
    local viewer = createWorldGame(world, jobId)
    local seen = viewer.store.viewAsync(WORLD_ID)
    if not seen.ok then
        error(`the view was refused: {seen.reason}`)
    end
    local terrain = seen.value.read(viewer.terrain)
    return if terrain ~= nil then terrain.ticks else nil, seen.value.held
end

return function(spec: SpecTypes.Spec)
    spec.test("a world is held by a server with no player, saved, released at close, then taken", function(expect)
        local world = createMemoryWorld()
        local a = createWorldGame(world, "job-a")
        expect.equal(a.store.nameOf(WORLD_ID), { store = "worlds.world", key = "ww-1234" }, "a store of worlds")
        local loaded = a.store.loadAsync(WORLD_ID)
        expect.truthy(loaded.ok, "loaded by the server alone")
        expect.equal(world.players("job-a").kicks, {}, "no player was asked for")
        for _ = 1, 3 do
            expect.truthy(a.store.apply(WORLD_ID, a.tick, 1).ok, "changed by an operation")
        end
        expect.equal(a.ticks(), 3)
        local info = a.store.info(WORLD_ID)
        expect.equal(if info ~= nil then info.userIds else nil, {}, "no user id on the key of a world")

        world.advance(RENEW_SECONDS * 2 + 1)
        local seen, held = viewTicks(world, "job-v")
        expect.equal(seen, 3, "the periodic save carried the ticks")
        expect.truthy(held, "and the record is still held")

        expect.truthy(a.store.apply(WORLD_ID, a.tick, 2).ok)
        world.close("job-a")
        expect.equal(a.store.state(WORLD_ID), "None", "released at BindToClose")
        local after = viewTicks(world, "job-w")
        expect.equal(after, 5, "the release carried what the last save had not")

        local b = createWorldGame(world, "job-b")
        expect.truthy(b.store.loadAsync(WORLD_ID).ok, "taken at once by the next server")
        expect.equal(b.ticks(), 5, "nothing lost across a clean handover")
        expect.equal(world.failures, {})
    end)

    spec.test("after a crash, the next server waits for the lock as for a player", function(expect)
        local world = createMemoryWorld()
        local a = createWorldGame(world, "job-a")
        expect.truthy(a.store.loadAsync(WORLD_ID).ok)
        a.store.apply(WORLD_ID, a.tick, 4)
        expect.equal(a.store.saveAsync(WORLD_ID), "Saved")
        a.store.apply(WORLD_ID, a.tick, 1)
        world.stop("job-a")

        local b = createWorldGame(world, "job-b")
        local result: { value: KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>? } = {}
        b.services.tasks.spawn(function()
            result.value = b.store.loadAsync(WORLD_ID)
        end)
        world.advance(1)
        expect.equal(result.value, nil, "the lock of the crashed server is still fresh: the load waits")
        expect.equal(b.store.state(WORLD_ID), "Loading")
        world.advance(RENEW_SECONDS * 4)
        local taken = result.value
        expect.truthy(taken ~= nil and taken.ok, "taken once the crashed holder stayed still")
        expect.equal(b.ticks(), 4, "what the crash lost is bounded by the last save")
        expect.truthy(b.store.apply(WORLD_ID, b.tick, 1).ok)
        world.close("job-b")
        expect.equal((viewTicks(world, "job-v")), 5)
    end)

    spec.test("a world is erased by its id, and no player path touches it", function(expect)
        local world = createMemoryWorld()
        local a = createWorldGame(world, "job-a")
        expect.truthy(a.store.loadAsync(WORLD_ID).ok)
        a.store.apply(WORLD_ID, a.tick, 1)
        local erased = a.store.eraseAsync(WORLD_ID)
        expect.truthy(erased.ok, "erased while held here: released first")
        expect.equal(a.store.state(WORLD_ID), "None")
        expect.equal((viewTicks(world, "job-v")), nil, "nothing left in the key")
        expect.equal(world.failures, {})
    end)
end
