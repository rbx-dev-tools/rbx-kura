-- The mark of a teleport that sent nobody (requirement A34, design 35.4), on every path that ends
-- such a teleport, and the shutdown that waits for its removal (E4). Each test holds one call in
-- flight with `interceptCalls`, so the order of events is fixed.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local interceptCalls = require("../../testing/interceptCalls")

local USER_ID = 1234567890
local STORE, KEY = "spec", "u1234567890"
-- How long the removal of the mark is held in flight: under the call timeout and the close budget.
local HELD_SECONDS = 2

type Coins = { balance: number }

type Game = {
    store: KuraTypes.Store,
    services: ServiceTypes.Services,
    earn: KuraTypes.Operation<number, nil>,
    coins: KuraTypes.Slice<Coins>,
    -- Whether the BindToClose callback returned, and whether the mark was gone from the key then.
    closed: { returned: boolean, markGone: boolean? },
}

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

local function createGame(world: TestingTypes.MemoryWorld, memory: TestingTypes.MemoryWorld, jobId: string): Game
    local services = world.server(jobId)
    local closed: { returned: boolean, markGone: boolean? } = { returned = false, markGone = nil }
    local bind = services.server.bindToClose
    services.server.bindToClose = function(callback: () -> ())
        bind(function()
            callback()
            closed.returned = true
            closed.markGone = not (storedProfile(memory))
        end)
    end
    local store = createStore({ services = services, storeName = STORE, freshOnJoin = true })
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })
    return { store = store, services = services, earn = earn, coins = coins, closed = closed }
end

local function balanceOf(game: Game): number?
    local held = game.store.read(USER_ID, game.coins)
    return if held then held.balance else nil
end

local function reasonOf(result: KuraTypes.ResultOf<nil, KuraTypes.TeleportRefusal>): string
    return if result.ok then "ok" else result.reason
end

-- A world whose calls of UpdateAsync go, one by one, to the steps the test sets: `steps[n]` runs
-- before the n-th call made once `armed` is set.
type Staged = {
    memory: TestingTypes.MemoryWorld,
    world: TestingTypes.MemoryWorld,
    steps: { () -> () },
    arm: () -> (),
}

local function stage(): Staged
    local memory = createMemoryWorld()
    local steps: { () -> () } = {}
    local armed = false
    local calls = 0
    local world = interceptCalls(memory, function(when: TestingTypes.FailWhen, op: string)
        if armed and when == "before" and op == "UpdateAsync" then
            calls += 1
            local step = steps[calls]
            if step ~= nil then
                step()
            end
        end
    end)
    return {
        memory = memory,
        world = world,
        steps = steps,
        arm = function()
            armed = true
        end,
    }
end

-- A player who left joins again on another server: fresh when no mark stayed.
local function nextJoinBalance(staged: Staged): number?
    local to = createGame(staged.memory, staged.memory, "job-b")
    assert(to.store.loadAsync(USER_ID).ok, "the next join loads")
    return balanceOf(to)
end

return function(spec: SpecTypes.Spec)
    spec.test("a shutdown during the write of a teleport returns once the mark is removed", function(expect)
        local staged = stage()
        local from = createGame(staged.world, staged.memory, "job-a")
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        -- 1: the write of the teleport, during which the server closes. 2: the removal of the mark,
        -- held in flight a while.
        staged.steps[1] = function()
            staged.memory.close("job-a")
        end
        staged.steps[2] = function()
            from.services.tasks.wait(HELD_SECONDS)
        end
        staged.arm()
        local result: { reason: string? } = {}
        from.services.tasks.spawn(function()
            result.reason = reasonOf(from.store.teleportAsync(USER_ID, function() end))
        end)
        staged.memory.advance(HELD_SECONDS + 3)
        expect.equal(result.reason, "Closing", "the player is not sent")
        expect.equal(from.closed.returned, true)
        expect.equal(from.closed.markGone, true, "BindToClose returned after the mark was removed (E4)")
        expect.equal(staged.memory.counts["teleport.markDropped"], 1)
        expect.equal(nextJoinBalance(staged), 0, "the next join starts fresh")
        expect.equal(#staged.memory.failures, 0)
    end)

    spec.test("a shutdown that begins while the mark is being removed waits for it", function(expect)
        local staged = stage()
        local from = createGame(staged.world, staged.memory, "job-a")
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        local released: { outcome: KuraTypes.SaveOutcome? } = {}
        -- 1: the player leaves while the write of the teleport is away. 2: the server closes once
        -- the session ended, while the removal of the mark is in flight.
        staged.steps[1] = function()
            from.services.tasks.spawn(function()
                released.outcome = from.store.releaseAsync(assert(from.store.sessionOf(USER_ID)), "Left")
            end)
        end
        staged.steps[2] = function()
            staged.memory.close("job-a")
            from.services.tasks.wait(HELD_SECONDS)
        end
        staged.arm()
        local result: { reason: string? } = {}
        from.services.tasks.spawn(function()
            result.reason = reasonOf(from.store.teleportAsync(USER_ID, function() end))
        end)
        staged.memory.advance(HELD_SECONDS + 3)
        expect.equal(result.reason, "Closing", "the shutdown began before the teleport answered")
        expect.equal(released.outcome, "Saved")
        expect.equal(from.closed.returned, true)
        expect.equal(from.closed.markGone, true, "BindToClose returned after the mark was removed (E4)")
        expect.equal(nextJoinBalance(staged), 0, "the next join starts fresh")
        expect.equal(#staged.memory.failures, 0)
    end)

    spec.test("a teleport write that answers Unknown but landed, then a release: the mark goes", function(expect)
        local staged = stage()
        local from = createGame(staged.world, staged.memory, "job-a")
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        local released: { outcome: KuraTypes.SaveOutcome? } = {}
        staged.steps[1] = function()
            from.services.tasks.spawn(function()
                released.outcome = from.store.releaseAsync(assert(from.store.sessionOf(USER_ID)), "Left")
            end)
        end
        staged.memory.failNext("UpdateAsync", KEY, "after")
        staged.arm()
        local sends = 0
        local result = from.store.teleportAsync(USER_ID, function()
            sends += 1
        end)
        staged.memory.advance(3)
        expect.equal(sends, 0, "a player who is gone is not sent")
        expect.equal(reasonOf(result), "Releasing")
        expect.equal(released.outcome, "Saved", "the release recognised the teleport's write as its own")
        local marked, balance = storedProfile(staged.memory)
        expect.equal(marked, false, "the mark of a teleport that sent nobody is gone")
        expect.equal(balance, 7)
        expect.equal(nextJoinBalance(staged), 0, "the next join starts fresh")
        expect.equal(#staged.memory.failures, 0)
    end)

    spec.test("an unknown teleport write that landed, for a player who left: the mark goes", function(expect)
        local staged = stage()
        local from = createGame(staged.world, staged.memory, "job-a")
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        local gone = false
        staged.memory.failNext("UpdateAsync", KEY, "after")
        local result = from.store.teleportAsync(USER_ID, function() end, function(): boolean
            return gone
        end)
        expect.equal(reasonOf(result), "SaveUnknown")
        gone = true
        staged.memory.advance(3)
        expect.equal(from.store.sessionOf(USER_ID), nil, "nothing is loaded again")
        local marked, balance = storedProfile(staged.memory)
        expect.equal(marked, false, "the mark of a teleport that sent nobody is gone")
        expect.equal(balance, 7)
        expect.equal(nextJoinBalance(staged), 0, "the next join starts fresh")
        expect.equal(#staged.memory.failures, 0)
    end)

    spec.test("a call to teleport that raises for a player who left: the mark goes", function(expect)
        local staged = stage()
        local from = createGame(staged.world, staged.memory, "job-a")
        expect.truthy(from.store.loadAsync(USER_ID).ok)
        from.store.apply(USER_ID, from.earn, 7)
        local gone = false
        local result = from.store.teleportAsync(USER_ID, function()
            gone = true
            error("the place is closed", 0)
        end, function(): boolean
            return gone
        end)
        expect.equal(reasonOf(result), "ReloadFailed")
        expect.equal(from.store.sessionOf(USER_ID), nil, "nothing is loaded again")
        local marked, balance = storedProfile(staged.memory)
        expect.equal(marked, false, "the mark of a teleport that sent nobody is gone")
        expect.equal(balance, 7)
        expect.equal(nextJoinBalance(staged), 0, "the next join starts fresh")
        expect.equal(#staged.memory.failures, 0)
    end)
end
