-- The periodic saves under the request budget (requirements E3, E6, design 23.4), from the public
-- API on the memory world, whose servers are given a budget port here: the allowance the reserve
-- leaves, the order of the classes, a low server budget, a throttle code, and `saveAsync` limited.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local FIRST_USER = 1234567890

type Coins = { balance: number }

-- What the spec sets and reads of one server: how many players it says it has, what its budgets
-- report, the error its next UpdateAsync raises, and when each UpdateAsync left, by key.
type Server = {
    playerData: PlayerDataTypes.PlayerData,
    coins: PlayerDataTypes.Slice<Coins>,
    players: number,
    available: number,
    raise: string?,
    -- How many times a budget was read.
    reads: number,
    writes: { [string]: { number } },
    world: TestingTypes.MemoryWorld,
}

local function createServer(reserve: number?, players: number): Server
    local world = createMemoryWorld()
    local services = world.server("job-a")
    local server: Server
    local get = services.dataStores.get
    services.dataStores.get = function(name: string): ServiceTypes.DataStore
        local store = get(name)
        return {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform)
                local sent = server.writes[key] or {}
                server.writes[key] = sent
                table.insert(sent, services.clocks.clock())
                local message = server.raise
                if message ~= nil then
                    server.raise = nil
                    error(message, 0)
                end
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                return store:SetAsync(key, value)
            end,
        }
    end
    services.budget = {
        available = function(_: ServiceTypes.RequestType): number
            server.reads += 1
            return server.available
        end,
        players = function(): number
            return server.players
        end,
    }
    local playerData = createPlayerData({
        services = services,
        game = "spec",
        dataVersion = 1,
        environment = "test",
        budgetReserve = reserve,
    })
    local empty: Coins = { balance = 0 }
    local noError: string? = nil
    local built: Server = {
        playerData = playerData,
        coins = playerData.slice({ key = "coins", default = empty }),
        players = players,
        available = 1000000,
        raise = noError,
        reads = 0,
        writes = {},
        world = world,
    }
    server = built
    return server
end

local function keyOf(userId: number): string
    return `u{userId}`
end

-- The longest time between two writes of a key, and how many it had.
local function gaps(server: Server, userId: number): (number, number)
    local sent: { number } = server.writes[keyOf(userId)] or {}
    local longest = 0
    for index = 2, #sent do
        longest = math.max(longest, sent[index] - sent[index - 1])
    end
    return longest, #sent
end

local function earn(server: Server, userId: number)
    server.coins.update(userId, function(data: Coins): Coins
        return { balance = data.balance + 1 }
    end)
end

return function(spec: SpecTypes.Spec)
    spec.test("with room in the budget a record is saved at every period", function(expect)
        local server = createServer(nil, 1)
        expect.truthy(server.playerData.loadAsync(FIRST_USER).ok)
        server.world.advance(300)
        local longest, count = gaps(server, FIRST_USER)
        expect.truthy(count >= 30, `a write every {SessionFormat.RENEW_PERIOD_SECONDS} s, got {count} in 300 s`)
        expect.truthy(longest <= SessionFormat.RENEW_PERIOD_SECONDS, `no renewal is late, got {longest} s`)
        expect.equal(server.world.counts["budget.deferred"], nil)
    end)

    spec.test("a reserve the renewals do not fit under stretches them, within the lease", function(expect)
        -- Twenty players bring 400 writes a minute: a reserve of 0.99 leaves the library 4, where
        -- the renewal of the one record it holds takes 6.
        local server = createServer(0.99, 20)
        expect.truthy(server.playerData.loadAsync(FIRST_USER).ok)
        local frozen = 0
        for _ = 1, 600 do
            server.world.advance(1)
            if not server.playerData.canMoveValue(FIRST_USER) then
                frozen += 1
            end
        end
        local longest, count = gaps(server, FIRST_USER)
        expect.truthy(count <= 4 * 10 + 1, `the library kept to 4 writes a minute, got {count} in 10 minutes`)
        expect.truthy(longest <= SessionFormat.RENEW_STRETCH_SECONDS + 0.5, `never past the stretch, got {longest} s`)
        expect.equal(frozen, 0, "the lease never ran out: the exits stayed open")
        expect.truthy((server.world.counts["budget.deferred"] or 0) > 0, "the waits are counted")
        expect.equal(#server.world.failures, 0)
    end)

    spec.test("a save that carries changes goes before a renewal that carries none", function(expect)
        -- Twenty players, a reserve of 0.97: 12 writes a minute, where the renewals of the two
        -- records held take 12.
        local server = createServer(0.97, 20)
        local busy, idle = FIRST_USER, FIRST_USER + 1
        expect.truthy(server.playerData.loadAsync(busy).ok)
        expect.truthy(server.playerData.loadAsync(idle).ok)
        for _ = 1, 600 do
            server.world.advance(1)
            earn(server, busy)
        end
        local _, changed = gaps(server, busy)
        local _, renewed = gaps(server, idle)
        expect.truthy(changed > renewed, `the changes went first: {changed} saves against {renewed} renewals`)
        expect.truthy(changed + renewed <= 12 * 10 + 2, `within the allowance, got {changed + renewed}`)
        local longest = gaps(server, idle)
        expect.truthy(
            longest <= SessionFormat.RENEW_STRETCH_SECONDS + 0.5,
            `the idle record kept its lease: {longest} s`
        )
    end)

    spec.test("on a small server the saves that cannot wait never stretch a renewal", function(expect)
        -- One player and the default reserve: half of the 20 writes the player brings would be 10
        -- a minute, which the renewals and a few visits fill. Nothing is under pressure: the
        -- allowance is measured against the base of the experience, and no renewal waits.
        local server = createServer(nil, 1)
        expect.truthy(server.playerData.loadAsync(FIRST_USER).ok)
        for round = 1, 30 do
            server.world.advance(10)
            -- A visit: a load and a release, two writes that cannot wait.
            local visitor = server.playerData.loadAsync(FIRST_USER + round)
            expect.truthy(visitor.ok)
            if visitor.ok then
                server.playerData.releaseAsync(visitor.value)
            end
        end
        local longest, count = gaps(server, FIRST_USER)
        expect.truthy(count >= 30, `a write every period, got {count} in 300 s`)
        expect.truthy(longest <= SessionFormat.RENEW_PERIOD_SECONDS, `no renewal is late, got {longest} s`)
        expect.equal(server.world.counts["budget.deferred"], nil)

        -- A server budget that is low is real pressure: the renewals wait for it.
        server.available = 1
        server.world.advance(30)
        expect.truthy((server.world.counts["budget.deferred"] or 0) > 0)
    end)

    spec.test("a low server budget holds the renewals back, and is not polled in a loop", function(expect)
        local server = createServer(nil, 1)
        expect.truthy(server.playerData.loadAsync(FIRST_USER).ok)
        server.world.advance(5)
        server.available = 0
        server.reads = 0
        server.world.advance(120)
        local longest, count = gaps(server, FIRST_USER)
        expect.truthy(count <= 8, `one write per stretch, got {count} in 125 s`)
        expect.truthy(longest >= SessionFormat.RENEW_STRETCH_SECONDS - 0.5, `stretched, got {longest} s`)
        expect.truthy(longest <= SessionFormat.RENEW_STRETCH_SECONDS + 0.5, `and no further, got {longest} s`)
        expect.truthy(server.reads <= 120, `the budget is read every few seconds, not in a loop: {server.reads} reads`)
        expect.equal(server.playerData.canMoveValue(FIRST_USER), true)

        -- The budget is back: the period is back too.
        server.available = 1000000
        server.world.advance(30)
        local before = #server.writes[keyOf(FIRST_USER)]
        server.world.advance(60)
        expect.truthy(#server.writes[keyOf(FIRST_USER)] - before >= 6, "a write every period again")
    end)

    spec.test("a throttle code holds back every write that can wait, longer for the experience", function(expect)
        for _, case in
            {
                {
                    message = "StandardWrite request was throttled by game server limits or the request queue was full.",
                    least = 5,
                    most = 7,
                    count = "budget.throttled.server",
                },
                {
                    message = "StandardWrite request was throttled by experience limits.",
                    least = 20,
                    most = 30,
                    count = "budget.throttled.experience",
                },
            }
        do
            local server = createServer(nil, 2)
            local hit, other = FIRST_USER, FIRST_USER + 1
            expect.truthy(server.playerData.loadAsync(hit).ok)
            server.world.advance(4)
            expect.truthy(server.playerData.loadAsync(other).ok)
            -- The next write is the renewal of the first record, at 10 s: it meets the code.
            server.raise = case.message
            server.world.advance(6.5)
            expect.equal(server.raise, nil, "the renewal met the code")
            expect.equal(server.world.counts[case.count], 1)
            local met = server.writes[keyOf(hit)][#server.writes[keyOf(hit)]]
            server.world.advance(60)
            local retried = server.writes[keyOf(hit)][3] - met
            expect.truthy(retried >= case.least and retried <= case.most, `the retry waited {retried} s`)
            -- The other record was due 4 s later: its renewal waits for the end of the pause, and
            -- never past its stretch.
            local sent = server.writes[keyOf(other)]
            local renewal = sent[2] - sent[1]
            local expected = math.min(4 + case.least, SessionFormat.RENEW_STRETCH_SECONDS)
            expect.truthy(renewal >= expected, `the other renewal came {renewal} s after its load`)
            expect.truthy(renewal <= SessionFormat.RENEW_STRETCH_SECONDS + 0.5, `within the stretch: {renewal} s`)
        end
    end)

    spec.test("saveAsync is limited per record, and refused while the budget has no room", function(expect)
        local server = createServer(nil, 1)
        expect.truthy(server.playerData.loadAsync(FIRST_USER).ok)
        local outcomes: { string } = {}
        for _ = 1, 8 do
            earn(server, FIRST_USER)
            table.insert(outcomes, server.playerData.saveAsync(FIRST_USER))
        end
        expect.equal(outcomes, { "Saved", "Saved", "Saved", "Saved", "Saved", "Saved", "Failed", "Failed" })
        expect.equal(#server.writes[keyOf(FIRST_USER)], 1 + 6, "a refused save sends nothing")
        expect.equal(server.world.counts["save.limited"], 2)
        expect.equal(server.playerData.canMoveValue(FIRST_USER), true, "a refused save freezes nothing")

        -- The periodic save carries what the refused saves did not send.
        server.world.advance(SessionFormat.RENEW_PERIOD_SECONDS)
        expect.equal(#server.writes[keyOf(FIRST_USER)], 1 + 6 + 1)
        server.world.advance(60)
        earn(server, FIRST_USER)
        expect.equal(server.playerData.saveAsync(FIRST_USER), "Saved", "a minute later the game may save again")

        -- No room for a save with changes: the allowance of a minute is used.
        local tight = createServer(0.99, 20)
        expect.truthy(tight.playerData.loadAsync(FIRST_USER).ok)
        earn(tight, FIRST_USER)
        expect.equal(tight.playerData.saveAsync(FIRST_USER), "Saved")
        earn(tight, FIRST_USER)
        expect.equal(tight.playerData.saveAsync(FIRST_USER), "Saved")
        earn(tight, FIRST_USER)
        expect.equal(
            tight.playerData.saveAsync(FIRST_USER),
            "Failed",
            "4 writes a minute, less the room of those that cannot wait"
        )
        expect.equal(#tight.writes[keyOf(FIRST_USER)], 3)
    end)
end
