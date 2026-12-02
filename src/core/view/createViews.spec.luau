-- The view of a record with no session (requirement A17, design 29.1), through `viewAsync`: what it
-- answers while another server holds the record, that it never writes, its cache, its one read
-- for the calls in flight, and its budget.
local BudgetFormat = require("../budget/BudgetFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local ViewFormat = require("./ViewFormat")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local interceptCalls = require("../../testing/interceptCalls")

type Coins = createCoinsGame.Coins

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

-- The calls the servers made through a watched world, by kind. A read may be held away.
type Watched = {
    world: TestingTypes.MemoryWorld,
    calls: { [string]: number },
    hold: { seconds: number, wait: ((seconds: number) -> number)? },
}

local function watch(world: TestingTypes.MemoryWorld): Watched
    local watched: Watched = { world = world, calls = {}, hold = { seconds = 0, wait = nil } }
    watched.world = interceptCalls(world, function(when: TestingTypes.FailWhen, op: string)
        if when ~= "before" then
            return
        end
        watched.calls[op] = (watched.calls[op] or 0) + 1
        local wait = watched.hold.wait
        if op == "GetAsync" and watched.hold.seconds > 0 and wait ~= nil then
            wait(watched.hold.seconds)
        end
    end)
    return watched
end

-- An instance that only views, with the coins slice of `createCoinsGame` and its own reads a minute.
local function startViewer(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    readsPerMinute: number?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Coins>)
    local playerData = createPlayerData({
        services = world.server(jobId),
        game = "spec",
        dataVersion = 1,
        environment = "test",
        viewReadsPerMinute = readsPerMinute,
    })
    local empty: Coins = { balance = 0 }
    return playerData, playerData.slice({ key = "coins", default = empty })
end

-- The coins a view shows, "none" for a record that does not exist, or the reason it was refused.
local function coinsOf(playerData: PlayerDataTypes.PlayerData, coins: PlayerDataTypes.Slice<Coins>, id: number): unknown
    local viewed = playerData.viewAsync(id)
    if not viewed.ok then
        return viewed.reason
    end
    local value = viewed.value.read(coins)
    return if value then value.balance else "none"
end

return function(spec: SpecTypes.Spec)
    spec.test("a record another server holds shows its last save, marked held, with no write", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        local watched = watch(world)
        local viewer, coins = startViewer(watched.world, "job-b")
        holder.playerData.loadAsync(USER)
        holder.playerData.apply(USER, holder.earn, 40)
        expect.equal(holder.playerData.saveAsync(USER), "Saved")
        holder.playerData.apply(USER, holder.earn, 2)
        local before = world.stored(STORE, KEY)

        local viewed = viewer.viewAsync(USER)
        expect.truthy(viewed.ok)
        if viewed.ok then
            expect.equal(viewed.value.exists, true)
            expect.equal(viewed.value.held, true, "another server holds it")
            local value = viewed.value.read(coins)
            expect.equal(value and value.balance, 40, "the last save, not the memory of the holder")
        end
        expect.equal(watched.calls, { GetAsync = 1 }, "one read and no UpdateAsync, no SetAsync")
        expect.equal(world.stored(STORE, KEY), before, "the key is as it was")
        expect.equal(holder.balance(USER), 42, "the holder keeps its session")
        expect.equal(viewer.read(USER, coins), nil, "and the viewer holds nothing")

        -- Released, the record is no longer marked held.
        world.advance(ViewFormat.SECONDS + 1)
        local session = holder.playerData.sessionOf(USER)
        if session ~= nil then
            expect.equal(holder.playerData.releaseAsync(session), "Saved")
        end
        local free = viewer.viewAsync(USER)
        expect.equal(if free.ok then free.value.held else free.reason, false)
        expect.equal(coinsOf(viewer, coins, USER), 42)
    end)

    spec.test("the record this server holds is answered from memory with no request", function(expect)
        local watched = watch(createMemoryWorld())
        local game = createCoinsGame(watched.world, "job-a")
        game.playerData.loadAsync(USER)
        game.playerData.apply(USER, game.earn, 9)
        local calls = table.clone(watched.calls)
        local viewed = game.playerData.viewAsync(USER)
        expect.equal(watched.calls, calls, "no request")
        expect.truthy(viewed.ok)
        if viewed.ok then
            expect.equal(viewed.value.held, false, "no other server holds it")
            local value = viewed.value.read(game.coins)
            expect.equal(value, { balance = 9 }, "what memory holds, saved or not")
            expect.truthy(value ~= nil and table.isfrozen(value), "frozen")
        end
    end)

    spec.test("a second view within the cache time sends no request, one after it sends one", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        holder.playerData.loadAsync(USER)
        holder.playerData.apply(USER, holder.earn, 5)
        holder.playerData.saveAsync(USER)
        local watched = watch(world)
        local viewer, coins = startViewer(watched.world, "job-b")
        expect.equal(coinsOf(viewer, coins, USER), 5)
        holder.playerData.apply(USER, holder.earn, 5)
        holder.playerData.saveAsync(USER)
        world.advance(ViewFormat.SECONDS - 1)
        expect.equal(coinsOf(viewer, coins, USER), 5, "the kept view")
        expect.equal(watched.calls.GetAsync, 1)
        world.advance(2)
        expect.equal(coinsOf(viewer, coins, USER), 10, "read again once past the cache time")
        expect.equal(watched.calls.GetAsync, 2)
    end)

    spec.test("views in flight for one record make one request and get the same answer", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        holder.playerData.loadAsync(USER)
        holder.playerData.apply(USER, holder.earn, 3)
        holder.playerData.saveAsync(USER)
        local watched = watch(world)
        local services = watched.world.server("job-b")
        watched.hold = { seconds = 1, wait = services.tasks.wait }
        local viewer, coins = startViewer(watched.world, "job-c")
        local answers: { unknown } = {}
        for _ = 1, 3 do
            services.tasks.spawn(function()
                table.insert(answers, coinsOf(viewer, coins, USER))
            end)
        end
        expect.equal(#answers, 0, "the read is away")
        world.advance(2)
        expect.equal(answers, { 3, 3, 3 })
        expect.equal(watched.calls.GetAsync, 1, "one request for the three")
    end)

    spec.test("a failed read answers ReadFailed and is not kept", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        holder.playerData.loadAsync(USER)
        holder.playerData.saveAsync(USER)
        local viewer, coins = startViewer(world, "job-b")
        world.failNext("GetAsync", KEY, "before")
        expect.equal(coinsOf(viewer, coins, USER), "ReadFailed")
        expect.equal(coinsOf(viewer, coins, USER), 0, "the next view reads again")
    end)

    spec.test("a throttle code on the read pauses the views of the instance", function(expect)
        local world = createMemoryWorld()
        local throttling = { on = true }
        local throttled = interceptCalls(world, function(when: TestingTypes.FailWhen, op: string)
            if when == "before" and op == "GetAsync" and throttling.on then
                error("StandardRead request was throttled by game server limits or the request queue was full.", 0)
            end
        end)
        local viewer, coins = startViewer(throttled, "job-b")
        local other, otherCoins = startViewer(world, "job-c")
        expect.equal(coinsOf(viewer, coins, USER), "ReadFailed")
        throttling.on = false
        expect.equal(coinsOf(viewer, coins, USER), "Limited", "paused after a throttle code")
        expect.equal(coinsOf(other, otherCoins, USER), "none", "another server is not")
        world.advance(BudgetFormat.SERVER_PAUSE_SECONDS + 1)
        expect.equal(coinsOf(viewer, coins, USER), "none")
    end)

    spec.test("past its reads a minute, a view is refused with Limited and sends nothing", function(expect)
        local watched = watch(createMemoryWorld())
        local viewer, coins = startViewer(watched.world, "job-b")
        for index = 1, ViewFormat.READS_PER_MINUTE do
            expect.equal(coinsOf(viewer, coins, index), "none", "an absent key")
        end
        expect.equal(coinsOf(viewer, coins, ViewFormat.READS_PER_MINUTE + 1), "Limited")
        expect.equal(watched.calls.GetAsync, ViewFormat.READS_PER_MINUTE)
        expect.equal(coinsOf(viewer, coins, 1), "none", "a kept view is still answered")
        watched.world.advance(ViewFormat.WINDOW_SECONDS + 1)
        expect.equal(coinsOf(viewer, coins, ViewFormat.READS_PER_MINUTE + 1), "none", "the minute passed")
    end)

    spec.test("a view leaves the server the read budget a load needs", function(expect)
        local left = { count = ViewFormat.BUDGET_FLOOR }
        local watched = watch(createMemoryWorld())
        local budgeted = table.clone(watched.world)
        budgeted.server = function(jobId: string): ServiceTypes.Services
            local services = watched.world.server(jobId)
            services.budget = {
                available = function(requestType: ServiceTypes.RequestType): number
                    return if requestType == "GetAsync" then left.count else 1000
                end,
                players = function(): number
                    return 0
                end,
            }
            return services
        end
        local game = createCoinsGame(budgeted, "job-b")
        expect.equal(coinsOf(game.playerData, game.coins, USER), "Limited", "the floor is the loads'")
        expect.equal(watched.calls.GetAsync, nil, "refused before anything is sent")
        left.count = ViewFormat.BUDGET_FLOOR + 1
        expect.equal(coinsOf(game.playerData, game.coins, USER), "none")
        expect.equal(watched.calls.GetAsync, 1)
        -- The floor is the views' only: a load on the same server reads all the same.
        left.count = 1
        local loaded = game.playerData.loadAsync(USER)
        expect.truthy(loaded.ok)
    end)

    spec.test("the oldest view leaves once more records than the limit are kept", function(expect)
        local watched = watch(createMemoryWorld())
        local viewer, coins = startViewer(watched.world, "job-b", 1000)
        for index = 1, ViewFormat.ENTRIES + 1 do
            coinsOf(viewer, coins, index)
        end
        local sent = watched.calls.GetAsync
        expect.equal(sent, ViewFormat.ENTRIES + 1)
        coinsOf(viewer, coins, ViewFormat.ENTRIES + 1)
        coinsOf(viewer, coins, 2)
        expect.equal(watched.calls.GetAsync, sent, "the newest are kept")
        coinsOf(viewer, coins, 1)
        expect.equal(watched.calls.GetAsync, sent + 1, "the oldest was not")
    end)
end
