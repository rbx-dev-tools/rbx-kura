-- The game-pass module on the real core (requirement T7): a free trial never becomes a permanent
-- good, what a trial unlocks is recomputed at each load, and a failed check is never "not owned".
local GamePassFormat = require("./GamePassFormat")
local GamePassTypes = require("./GamePassTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createGamePasses = require("./createGamePasses")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local readRecord = require("../../core/record/readRecord")

local USER = 1234567890
local VIP = 98765
-- The coins the permanent good of the pass gives.
local GOOD = 1000

-- What the platform answers for the pass: owned, in a trial, neither, or a check that raises.
type Answer = "owned" | "trial" | "none" | "raise"

type Server = {
    game: createCoinsGame.CoinsGame,
    passes: GamePassTypes.GamePasses,
    checks: () -> number,
}

local function startServer(world: TestingTypes.MemoryWorld, job: string, answers: { Answer }): Server
    local game = createCoinsGame(world, job)
    local checks = 0
    local passes = createGamePasses(game.playerData, {
        passes = { vip = VIP },
        check = function(_: number, _: number): GamePassTypes.Ownership
            checks += 1
            local answer = answers[1]
            if answer == "raise" then
                error("HTTP 500 (Internal Server Error)", 0)
            end
            return { owned = answer == "owned", active = answer == "owned" or answer == "trial" }
        end,
    })
    passes.onOwned("vip", game.earn, function(_: number): number
        return GOOD
    end)
    return {
        game = game,
        passes = passes,
        checks = function(): number
            return checks
        end,
    }
end

local function load(world: TestingTypes.MemoryWorld, server: Server): boolean
    local result = server.game.startLoad(USER)
    for _ = 1, 120 do
        if result() ~= nil then
            break
        end
        world.advance(1)
    end
    local loaded = result()
    return loaded ~= nil and loaded.ok
end

local function leave(server: Server)
    local session = server.game.playerData.sessionOf(USER)
    if session == nil then
        error("the record is not held", 0)
    end
    server.game.playerData.releaseAsync(session)
end

local function storedCoins(world: TestingTypes.MemoryWorld, server: Server): (number?, unknown)
    local name = server.game.playerData.nameOf(USER)
    local record = readRecord(world.stored(name.store, name.key))
    if record == nil then
        return nil, nil
    end
    local data = asTable(record.data.coins)
    local balance = if data ~= nil then data.balance else nil
    return if type(balance) == "number" then balance else nil, record.zones[GamePassFormat.ZONE]
end

return function(spec: SpecTypes.Spec)
    spec.test("a trial unlocks for its session only, and ends with the player offline", function(expect)
        local world = createMemoryWorld()
        local answers: { Answer } = { "trial" }
        local a = startServer(world, "a", answers)
        expect.truthy(load(world, a))
        expect.equal(a.passes.status(USER, "vip"), "Trial")
        expect.truthy(a.passes.active(USER, "vip"), "the trial unlocks now")
        expect.equal(a.passes.owns(USER, "vip"), false, "a trial is not a purchase")
        expect.equal(a.game.balance(USER), 0, "no permanent good on a trial")
        expect.equal(a.game.playerData.saveAsync(USER), "Saved")
        local coins, zone = storedCoins(world, a)
        expect.equal(coins, 0)
        expect.equal(zone, nil, "nothing of the trial is stored")

        leave(a)
        -- The trial ends while the player is away; no event says so.
        answers[1] = "none"
        local b = startServer(world, "b", answers)
        expect.truthy(load(world, b))
        expect.equal(b.passes.status(USER, "vip"), "None", "checked again at the load")
        expect.equal(b.passes.active(USER, "vip"), false)
        expect.equal(b.game.balance(USER), 0)
    end)

    spec.test("a trial converted to a purchase grants the good once, in the same write as the pass", function(expect)
        local world = createMemoryWorld()
        local answers: { Answer } = { "trial" }
        local a = startServer(world, "a", answers)
        expect.truthy(load(world, a))
        expect.equal(a.game.balance(USER), 0)
        answers[1] = "owned"
        expect.equal(a.passes.refresh(USER), { vip = "Owned" })
        expect.equal(a.game.balance(USER), GOOD)
        a.passes.refresh(USER)
        expect.equal(a.game.balance(USER), GOOD, "a second check grants nothing")
        expect.equal(world.counts[GamePassFormat.COUNT_GRANTED], 1)
        expect.equal(a.game.playerData.saveAsync(USER), "Saved")
        local coins, zone = storedCoins(world, a)
        expect.equal(coins, GOOD)
        expect.equal(zone, { [tostring(VIP)] = true })

        leave(a)
        local b = startServer(world, "b", answers)
        expect.truthy(load(world, b))
        expect.equal(b.game.balance(USER), GOOD, "granted once per record, not once per server")
        expect.truthy(b.passes.owns(USER, "vip"))
    end)

    spec.test("a failed check is tried again, then Unknown, and never takes a bought pass away", function(expect)
        local world = createMemoryWorld()
        local answers: { Answer } = { "owned" }
        local a = startServer(world, "a", answers)
        expect.truthy(load(world, a))
        expect.equal(a.game.playerData.saveAsync(USER), "Saved")
        leave(a)

        answers[1] = "raise"
        local b = startServer(world, "b", answers)
        expect.truthy(load(world, b))
        expect.equal(b.passes.status(USER, "vip"), "Unknown", "not answered yet")
        world.advance(30)
        expect.equal(b.checks(), #GamePassFormat.CHECK_RETRY_SECONDS + 1, "every try was made")
        expect.equal(b.passes.status(USER, "vip"), "Unknown", "never None")
        expect.truthy(b.passes.owns(USER, "vip"), "the record holds the pass")
        expect.truthy(b.passes.active(USER, "vip"))
        expect.equal(b.game.balance(USER), GOOD)
    end)

    spec.test("a check that fails once and then answers is a purchase like any other", function(expect)
        local world = createMemoryWorld()
        local answers: { Answer } = { "raise" }
        local a = startServer(world, "a", answers)
        expect.truthy(load(world, a))
        expect.equal(a.passes.owns(USER, "vip"), false, "not known yet, not owned")
        answers[1] = "owned"
        world.advance(GamePassFormat.CHECK_RETRY_LAST_SECONDS * 2)
        expect.equal(a.passes.status(USER, "vip"), "Owned")
        expect.equal(a.game.balance(USER), GOOD)
    end)

    spec.test("observe tells the state at once, then each change, and the end of the session", function(expect)
        local world = createMemoryWorld()
        local answers: { Answer } = { "none" }
        local a = startServer(world, "a", answers)
        local seen: { string } = {}
        local stop = a.passes.observe(USER, "vip", function(status: GamePassTypes.Status, active: boolean)
            table.insert(seen, `{status} {active}`)
        end)
        expect.equal(seen, { "Unknown false" }, "called at once, before any load")
        expect.truthy(load(world, a))
        expect.equal(seen, { "Unknown false", "None false" }, "the check of the load")
        a.passes.refresh(USER)
        expect.equal(#seen, 2, "a check that changes nothing tells nothing")
        answers[1] = "trial"
        a.passes.refresh(USER)
        answers[1] = "owned"
        a.passes.refresh(USER)
        expect.equal(seen, { "Unknown false", "None false", "Trial true", "Owned true" })
        -- A listener of another player hears nothing of this one.
        local other = a.passes.observe(USER + 1, "vip", function(_: GamePassTypes.Status, _: boolean)
            table.insert(seen, "another player")
        end)
        expect.equal(seen[5], "another player", "told at once of its own player")
        leave(a)
        world.advance(5)
        expect.equal(seen[6], "Unknown false", "the end of the session")
        expect.equal(#seen, 6, "never of another player")
        stop()
        other()
        local b = startServer(world, "b", answers)
        expect.truthy(load(world, b))
        expect.equal(#seen, 6, "a stopped listener is not called")
        expect.fails(function()
            b.passes.observe(USER, "unknown", function(_: GamePassTypes.Status, _: boolean) end)
        end)
    end)

    spec.test("a revoked pass is told by its status, and stays active while the record holds it", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local owned = true
        local passes = createGamePasses(game.playerData, {
            passes = { badge = VIP },
            check = function(_: number, _: number): GamePassTypes.Ownership
                return { owned = owned, active = owned }
            end,
        })
        local seen: { string } = {}
        passes.observe(USER, "badge", function(status: GamePassTypes.Status, active: boolean)
            table.insert(seen, `{status} {active}`)
        end)
        local result = game.startLoad(USER)
        world.advance(1)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok)
        owned = false
        passes.refresh(USER)
        expect.equal(seen, { "Unknown false", "Owned true", "None true" }, "the record keeps the pass (T7)")
    end)

    spec.test("a pass is declared with a pass id, and a good only for a declared pass", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local check = function(_: number, _: number): GamePassTypes.Ownership
            return { owned = false, active = false }
        end
        expect.fails(function()
            createGamePasses(game.playerData, { passes = { vip = 1.5 }, check = check })
        end)
        local passes = createGamePasses(game.playerData, { passes = { vip = VIP }, check = check })
        expect.fails(function()
            passes.onOwned("other", game.earn, function(_: number): number
                return 1
            end)
        end)
    end)

    spec.test("a good whose arguments raise is refused, checked apart, and granted on a retry", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local passes = createGamePasses(game.playerData, {
            passes = { vip = VIP, gold = VIP + 1 },
            check = function(_: number, _: number): GamePassTypes.Ownership
                return { owned = true, active = true }
            end,
        })
        local raises = 1
        passes.onOwned("vip", game.earn, function(_: number): number
            if raises > 0 then
                raises -= 1
                error("the arguments of the good are broken", 0)
            end
            return GOOD
        end)
        passes.onOwned("gold", game.earn, function(_: number): number
            return 1
        end)
        local result = game.startLoad(USER)
        world.advance(1)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok)
        expect.equal(game.balance(USER), 1, "the other pass is granted at the load")
        expect.equal(passes.status(USER, "vip"), "Owned")
        expect.equal(world.counts[GamePassFormat.COUNT_GRANT_REFUSED], 1)
        world.advance(GamePassFormat.GRANT_RETRY_SECONDS[1] * 2)
        expect.equal(game.balance(USER), GOOD + 1, "the refused good is granted on its retry, in the session")
        world.advance(120)
        expect.equal(game.balance(USER), GOOD + 1, "once")
    end)
end
