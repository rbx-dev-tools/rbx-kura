-- The shared mode on the memory world (requirement P6, design 34): a guild bank and a counter
-- players write from two servers, a write that lands and raises, crashes on both sides of the shared
-- write, reads, erasure.
local Kura = require("./roblox_packages/Kura")
local KuraTypes = require("../../src/KuraTypes")
local SharedTypes = require("./SharedTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local createCoinsGame = require("../../src/testing/createCoinsGame")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createShared = require("./createShared")
local readSharedKey = require("./readSharedKey")

type Guild = { bank: number, members: { [string]: boolean } }
type Counter = { count: number }

local STORE = "spec.shared-guild"
local COUNTER_STORE = "spec.shared-eggs"
local ALICE, BOB = 1234567890, 1234567891

type Server = {
    game: createCoinsGame.CoinsGame,
    guilds: SharedTypes.Shared<Guild>,
    deposit: SharedTypes.Operation<number, nil, Guild>,
    withdraw: SharedTypes.Operation<number, string?, Guild>,
    join: SharedTypes.Operation<number, nil, Guild>,
    eggs: SharedTypes.Shared<Counter>,
    hatch: SharedTypes.Operation<nil, nil, Counter>,
}

local function start(world: TestingTypes.MemoryWorld, jobId: string): Server
    local game = createCoinsGame(world, jobId)
    local guilds = createShared(game.store, {
        kind = "guild",
        default = { bank = 0, members = {} } :: Guild,
        flushSeconds = 1,
    })
    local deposit = guilds.operation({
        name = "Guild.deposit",
        run = function(guild, amount: number)
            guild.bank += amount
            return guild, nil
        end,
    })
    local withdraw = guilds.operation({
        name = "Guild.withdraw",
        run = function(guild, amount: number): (Guild?, string?)
            if guild.bank < amount then
                return nil, "Poor"
            end
            guild.bank -= amount
            return guild, nil
        end,
    })
    guilds.withPlayer(deposit, { take = game.spend, giveBack = game.earn })
    guilds.withPlayer(withdraw, { give = game.earn })
    local join = guilds.operation({
        name = "Guild.join",
        run = function(guild, userId: number)
            guild.members[tostring(userId)] = true
            return guild, nil
        end,
    })
    guilds.forget(function(guild, userId)
        guild.members[tostring(userId)] = nil
        return guild
    end)
    local eggs = createShared(game.store, { kind = "eggs", default = { count = 0 } :: Counter, flushSeconds = 1 })
    local hatch = eggs.operation({
        name = "Eggs.hatch",
        run = function(counter, _: nil)
            counter.count += 1
            return counter, nil
        end,
    })
    return {
        game = game,
        guilds = guilds,
        deposit = deposit,
        withdraw = withdraw,
        join = join,
        eggs = eggs,
        hatch = hatch,
    }
end

local function storedOf(world: TestingTypes.MemoryWorld, storeName: string, key: string): SharedTypes.Stored?
    local stored = readSharedKey(world.stored(storeName, key))
    return stored
end

local function bankOf(world: TestingTypes.MemoryWorld): number?
    local stored = storedOf(world, STORE, "wg1")
    local data = if stored ~= nil then stored.data :: Guild else nil
    return if data ~= nil then data.bank else nil
end

local function load(server: Server, userId: number, coins: number?)
    local loaded = server.game.store.loadAsync(userId)
    assert(loaded.ok, "not loaded")
    if coins ~= nil then
        server.game.store.apply(userId, server.game.earn, coins)
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("deposits and withdrawals from two servers move every coin once", function(expect)
        local world = createMemoryWorld()
        local a, b = start(world, "job-a"), start(world, "job-b")
        load(a, ALICE, 50)
        load(b, BOB, 0)
        local deposit = a.guilds.applyFor(ALICE, "g1", a.deposit, 30)
        expect.equal(a.game.balance(ALICE), 20, "taken with the intent, at once")
        world.advance(1)
        expect.equal(deposit.status(), "done")
        expect.equal(bankOf(world), 30)
        local withdraw = b.guilds.applyFor(BOB, "g1", b.withdraw, 20)
        local tooMuch = b.guilds.applyFor(BOB, "g1", b.withdraw, 500)
        world.advance(2)
        expect.equal(withdraw.status(), "done")
        expect.equal(tooMuch.result(), { ok = false, reason = "Refused", detail = "Poor" })
        expect.equal(b.game.balance(BOB), 20, "given once the shared write applied")
        expect.equal(bankOf(world), 10)
        local guild = b.guilds.read("g1")
        expect.equal(guild and guild.bank, 10, "what the last write left, for read")
        expect.truthy(guild ~= nil and table.isfrozen(guild), "frozen")
    end)

    spec.test("a game's allow hook refuses a deposit and a withdrawal before they leave", function(expect)
        local world = createMemoryWorld()
        local a = start(world, "a")
        expect.truthy(a.game.store.loadAsync(ALICE).ok)
        expect.truthy(a.game.store.apply(ALICE, a.game.earn, 10).ok)
        a.game.store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
            return if request.origin == "debit" then "Closed" else nil
        end)
        local deposit = a.guilds.applyFor(ALICE, "g1", a.deposit, 5).result()
        local withdraw = a.guilds.applyFor(ALICE, "g1", a.withdraw, 5).result()
        expect.equal(deposit and not deposit.ok and deposit.reason, "Closed")
        expect.equal(withdraw and not withdraw.ok and withdraw.reason, "Closed")
        expect.equal(a.game.balance(ALICE), 10)
    end)

    spec.test("a deposit the shared value refuses gives the coins back", function(expect)
        local world = createMemoryWorld()
        local a = start(world, "job-a")
        load(a, ALICE, 50)
        world.put(STORE, "wg2", { shared = 1, version = 3, writers = {}, floor = 0, erased = true })
        local deposit = a.guilds.applyFor(ALICE, "g2", a.deposit, 30)
        world.advance(2)
        expect.equal(deposit.result(), { ok = false, reason = "Erased" })
        expect.equal(a.game.balance(ALICE), 50)
        local refused = a.guilds.applyFor(ALICE, "g2", a.deposit, 80)
        expect.equal(refused.result(), { ok = false, reason = "Refused", detail = 50 }, "what take answered")
    end)

    spec.test("a counter write that lands and raises is counted once", function(expect)
        local world = createMemoryWorld()
        local a, b = start(world, "job-a"), start(world, "job-b")
        load(a, ALICE)
        load(b, BOB)
        world.failNext("UpdateAsync", "weggs", "after")
        local first = a.eggs.applyFor(ALICE, "eggs", a.hatch, nil)
        b.eggs.applyFor(BOB, "eggs", b.hatch, nil)
        world.advance(1)
        expect.equal(first.status(), "pending", "the call raised: tried again later")
        a.eggs.applyFor(ALICE, "eggs", a.hatch, nil)
        world.advance(30)
        expect.equal(first.status(), "done")
        local stored = storedOf(world, COUNTER_STORE, "weggs")
        local data = if stored ~= nil then stored.data :: Counter else nil
        expect.equal(data and data.count, 3)
    end)

    spec.test("an intent saved and never sent is sent once by the next load", function(expect)
        local world = createMemoryWorld()
        local a = start(world, "job-a")
        load(a, ALICE, 50)
        world.failNext("UpdateAsync", "wg1", "before")
        a.guilds.applyFor(ALICE, "g1", a.deposit, 30)
        world.advance(0.5)
        world.stop("job-a")
        expect.equal(bankOf(world), nil, "the send failed and the server crashed")
        local b = start(world, "job-b")
        local result = b.game.startLoad(ALICE)
        world.advance(45)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "taken over")
        world.advance(2)
        expect.equal(bankOf(world), 30)
        expect.equal(b.game.balance(ALICE), 20)
    end)

    spec.test("a withdrawal applied whose give was never saved is given once at the next load", function(expect)
        local world = createMemoryWorld()
        local a = start(world, "job-a")
        load(a, ALICE, 0)
        world.put(
            STORE,
            "wg1",
            { shared = 1, version = 1, data = { bank = 100, members = {} }, writers = {}, floor = 0 }
        )
        a.guilds.applyFor(ALICE, "g1", a.withdraw, 40)
        world.advance(1)
        expect.equal(a.game.balance(ALICE), 40, "given in memory")
        world.stop("job-a")
        local b = start(world, "job-b")
        local result = b.game.startLoad(ALICE)
        world.advance(45)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "taken over")
        world.advance(2)
        expect.equal(b.game.balance(ALICE), 40, "given again from the log, once")
        expect.equal(bankOf(world), 60, "taken from the bank once")
        world.advance(30)
        local session = b.game.store.sessionOf(ALICE)
        assert(session ~= nil, "no session")
        expect.equal(b.game.store.releaseAsync(session), "Saved")
        local c = start(world, "job-c")
        load(c, ALICE)
        world.advance(5)
        expect.equal(c.game.balance(ALICE), 40, "the answer was saved with the give")
    end)

    spec.test("readAsync reads once per window, forget and erase", function(expect)
        local world = createMemoryWorld()
        local a, b = start(world, "job-a"), start(world, "job-b")
        local empty = a.guilds.readAsync("g3")
        expect.equal(if empty.ok then empty.value else empty.reason, { bank = 0, members = {} }, "the default")
        load(b, ALICE)
        b.guilds.applyFor(ALICE, "g3", b.join, ALICE).awaitAsync()
        local cached = a.guilds.readAsync("g3")
        expect.equal(if cached.ok then cached.value.members else cached.reason, {}, "within readSeconds")
        world.advance(31)
        local fresh = a.guilds.readAsync("g3")
        expect.equal(if fresh.ok then fresh.value.members else fresh.reason, { [tostring(ALICE)] = true })
        local forgotten: KuraTypes.Result<nil>? = nil
        Kura.internal.hostOf(a.game.store).services.tasks.spawn(function()
            forgotten = a.guilds.forgetAsync("g3", ALICE)
        end)
        world.advance(1)
        expect.equal(forgotten, { ok = true, value = nil })
        local after = a.guilds.read("g3")
        expect.equal(after and after.members, {})
        expect.equal(a.guilds.eraseAsync("g3"), { ok = true, value = nil })
        world.advance(31)
        expect.equal(b.guilds.readAsync("g3"), { ok = false, reason = "Erased" })
        expect.equal(world.stored(STORE, "wg3"), { shared = 1, version = 3, writers = {}, floor = 3, erased = true })
    end)
end
