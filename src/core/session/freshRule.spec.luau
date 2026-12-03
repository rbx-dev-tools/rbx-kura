-- `freshOnJoin` on the simulated services (requirement A34, design 35.4): a join starts from the
-- defaults, a teleport keeps everything, a failed teleport loads the data again, a slot follows
-- the visit of the profile, and a tool's quiet load clears nothing.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local hostOf = require("../store/hostOf")
local interceptCalls = require("../../testing/interceptCalls")

local USER_ID = 1234567890
local STORE, KEY = "spec", "u1234567890"

type Coins = { balance: number }
type Build = { blocks: number }

type Game = {
    store: KuraTypes.Store,
    earn: KuraTypes.Operation<number, nil>,
    place: KuraTypes.Operation<number, nil>,
    coins: KuraTypes.Slice<Coins>,
    build: KuraTypes.Slice<Build>,
    slot: KuraTypes.Id,
}

local function createGame(world: TestingTypes.MemoryWorld, jobId: string, fresh: boolean): Game
    local store = createStore({
        services = world.server(jobId),
        storeName = STORE,
        freshOnJoin = fresh,
        kinds = { slot = {} },
    })
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local build = store.slice<<Build>>({ key = "build", default = { blocks = 0 }, kind = "slot" })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })
    local place = build.operation({
        name = "Build.place",
        run = function(data, amount: number)
            return { blocks = data.blocks + amount }, nil
        end,
    })
    local slot = store.idOf({ kind = "slot", userId = USER_ID, slot = "1" })
    return { store = store, earn = earn, place = place, coins = coins, build = build, slot = slot }
end

local function balanceOf(game: Game): number?
    local held = game.store.read(USER_ID, game.coins)
    return if held then held.balance else nil
end

-- The released owner of the profile's key: whether a teleport marked it, and its stored coins.
local function storedProfile(world: TestingTypes.MemoryWorld): (boolean, number?)
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    local data = if record then asTable(record.data) else nil
    local coins = if data then asTable(data.coins) else nil
    local balance = if coins and type(coins.balance) == "number" then coins.balance else nil
    return owner ~= nil and owner.handoff == true, balance
end

local function release(game: Game, id: KuraTypes.Id): KuraTypes.SaveOutcome
    return game.store.releaseAsync(assert(game.store.sessionOf(id)), "Left")
end

return function(spec: SpecTypes.Spec)
    spec.test("a player who joins starts from the defaults, cleared in the key at once", function(expect)
        local world = createMemoryWorld()
        local live = createGame(world, "job-live", false)
        expect.truthy(live.store.loadAsync(USER_ID).ok)
        local liveInfo = live.store.info(USER_ID)
        expect.equal(if liveInfo ~= nil then liveInfo.cleared else nil, false, "nothing cleared without the option")
        live.store.apply(USER_ID, live.earn, 12)
        expect.equal(release(live, USER_ID), "Saved")
        expect.equal(select(2, storedProfile(world)), 12)

        local test = createGame(world, "job-test", true)
        expect.truthy(test.store.loadAsync(USER_ID).ok)
        expect.equal(balanceOf(test), 0, "the defaults")
        expect.equal(select(2, storedProfile(world)), nil, "write 1 cleared the key")
        local info = test.store.info(USER_ID)
        expect.equal(if info ~= nil then info.cleared else nil, true, "info says the load cleared the record")
        expect.equal(world.counts["load.cleared"], 1, "counted")
        world.advance(1)
        local events = 0
        for _, event in world.logs do
            if event.step == "fresh" and event.level == "info" then
                events += 1
            end
        end
        expect.equal(events, 1, "an event of the log, debug off")
        test.store.apply(USER_ID, test.earn, 3)
        expect.equal(release(test, USER_ID), "Saved")
        expect.equal(select(2, storedProfile(world)), 3)

        -- Leaving and joining again is a join: fresh again.
        expect.truthy(test.store.loadAsync(USER_ID).ok)
        expect.equal(balanceOf(test), 0)
        expect.equal(#world.failures, 0)
    end)

    spec.test("a teleport keeps everything, and its mark lives until the next load", function(expect)
        local world = createMemoryWorld()
        local from = createGame(world, "job-a", true)
        local to = createGame(world, "job-b", true)
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        local sent = from.store.teleportAsync(USER_ID, function()
            local marked, balance = storedProfile(world)
            expect.equal(marked, true, "marked by the teleport")
            expect.equal(balance, 7)
        end)
        expect.truthy(sent.ok)
        expect.truthy(to.store.loadAsync(USER_ID).ok)
        expect.equal(balanceOf(to), 7, "kept across the teleport")
        local kept = to.store.info(USER_ID)
        expect.equal(if kept ~= nil then kept.cleared else nil, false, "a teleport clears nothing")
        expect.equal(release(to, USER_ID), "Saved")
        local marked, balance = storedProfile(world)
        expect.equal(marked, false, "a departure leaves no mark")
        expect.equal(balance, 7)

        -- The next join, on either server, starts fresh.
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        expect.equal(balanceOf(from), 0)
        expect.equal(#world.failures, 0)
    end)

    spec.test("a teleport that fails after its release loads the data again here", function(expect)
        local world = createMemoryWorld()
        local game = createGame(world, "job-a", true)
        expect.truthy(game.store.loadAsync(USER_ID).ok)
        game.store.apply(USER_ID, game.earn, 5)
        local result = game.store.teleportAsync(USER_ID, function()
            error("the place is closed", 0)
        end)
        expect.equal(if result.ok then "ok" else result.reason, "SendFailed")
        expect.equal(balanceOf(game), 5, "the reload found the mark and kept the data")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a slot follows the visit of the profile across a teleport, and starts fresh on a join", function(expect)
        local world = createMemoryWorld()
        local live = createGame(world, "job-live", false)
        expect.truthy(live.store.loadAsync(USER_ID).ok)
        expect.truthy(live.store.createRecordAsync(live.slot).ok)
        live.store.apply(live.slot, live.place, 9)
        expect.equal(release(live, live.slot), "Saved")
        expect.equal(release(live, USER_ID), "Saved")

        local from = createGame(world, "job-a", true)
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        expect.truthy(from.store.loadAsync(from.slot).ok)
        expect.equal(from.store.read(from.slot, from.build), { blocks = 0 }, "a slot of an earlier visit")
        from.store.apply(from.slot, from.place, 4)
        expect.truthy(from.store.teleportAsync(USER_ID, function() end).ok)

        local to = createGame(world, "job-b", true)
        expect.truthy(to.store.loadAsync(USER_ID).ok)
        expect.truthy(to.store.loadAsync(to.slot).ok)
        expect.equal(to.store.read(to.slot, to.build), { blocks = 4 }, "the same visit keeps it")
        expect.equal(release(to, to.slot), "Saved")
        expect.equal(release(to, USER_ID), "Saved")

        expect.truthy(to.store.loadAsync(USER_ID).ok)
        expect.truthy(to.store.loadAsync(to.slot).ok)
        expect.equal(to.store.read(to.slot, to.build), { blocks = 0 }, "a new visit clears it")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a quiet load clears nothing, and unlocked is refused", function(expect)
        local world = createMemoryWorld()
        local live = createGame(world, "job-live", false)
        expect.truthy(live.store.loadAsync(USER_ID).ok)
        live.store.apply(USER_ID, live.earn, 9)
        expect.equal(release(live, USER_ID), "Saved")
        local tool = createGame(world, "job-tool", true)
        expect.truthy(tool.store.loadAsync(USER_ID, nil, "quiet").ok)
        expect.equal(balanceOf(tool), 9)
        expect.fails(function()
            createStore({ services = world.server("job-c"), storeName = STORE, mode = "unlocked", freshOnJoin = true })
        end, "freshOnJoin needs the session mode")
    end)

    spec.test(
        "a release asked for while a teleport's write is away removes its mark: the next join starts fresh",
        function(expect)
            local made: Game? = nil
            local armed = false
            local released: { outcome: KuraTypes.SaveOutcome? } = {}
            local memory = createMemoryWorld()
            local world = interceptCalls(memory, function(when: TestingTypes.FailWhen, op: string)
                local game = made
                if armed and when == "before" and op == "UpdateAsync" and game ~= nil then
                    -- The player leaves while the request is on its way: PlayerRemoving releases.
                    armed = false
                    hostOf(game.store).services.tasks.spawn(function()
                        released.outcome = release(game, USER_ID)
                    end)
                end
            end)
            local from = createGame(world, "job-a", true)
            made = from
            expect.truthy(from.store.loadAsync(USER_ID).ok)
            from.store.apply(USER_ID, from.earn, 7)

            armed = true
            local sends = 0
            local result = from.store.teleportAsync(USER_ID, function()
                sends += 1
            end)
            expect.equal(armed, false, "the release was asked for during the write")
            expect.equal(sends, 0, "a player who is gone is not sent")
            expect.equal(if result.ok then "ok" else result.reason, "Releasing")
            memory.advance(1)
            expect.equal(released.outcome, "Saved")
            local marked, balance = storedProfile(memory)
            expect.equal(marked, false, "the mark of a teleport that sent nobody is gone")
            expect.equal(balance, 7)

            local to = createGame(memory, "job-b", true)
            expect.truthy(to.store.loadAsync(USER_ID).ok)
            expect.equal(balanceOf(to), 0, "the next join starts fresh")
            expect.equal(#memory.failures, 0)
        end
    )
end
