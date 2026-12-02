-- The time away of requirement A20 (design 29.5, 33.3): two stamps of the data store service on
-- one key, the acquiring write of this session and the last owner write before it, folded into
-- `meta.clock` by whichever write came next. Never a server's clock.
local InboxTypes = require("../../modules/inbox/InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local deposit = require("../../modules/inbox/deposit")

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"
local HOUR = 3600

-- The same world, where the servers made from it read `os.time` `offset` seconds ahead.
local function skewed(world: TestingTypes.MemoryWorld, offset: number): TestingTypes.MemoryWorld
    local shifted = table.clone(world)
    shifted.server = function(jobId: string)
        local services = world.server(jobId)
        local clock, time = services.clocks.clock, services.clocks.time
        services.clocks = {
            clock = clock,
            time = function(): number
                return time() + offset
            end,
        }
        return services
    end
    return shifted
end

local function infoOf(playerData: PlayerDataTypes.PlayerData): PlayerDataTypes.RecordInfo
    local info = playerData.info(USER)
    if info == nil then
        error("no session is held")
    end
    return info
end

local function release(playerData: PlayerDataTypes.PlayerData)
    local session = playerData.sessionOf(USER)
    if session == nil then
        error("no session is held")
    end
    assert(playerData.releaseAsync(session) == "Saved", "the release landed")
end

return function(spec: SpecTypes.Spec)
    spec.test("across a release and a load on servers an hour apart, the time away is the service's", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        expect.truthy(a.playerData.loadAsync(USER).ok)
        local first = infoOf(a.playerData)
        expect.equal(first.awaySeconds, nil, "a first session has no time away")
        expect.equal(first.lastOwnerWrite, nil)
        world.advance(60)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local left = infoOf(a.playerData).updated or 0
        release(a.playerData)
        local released = left

        world.advance(600)
        local ahead = createCoinsGame(skewed(world, HOUR), "b")
        expect.truthy(ahead.playerData.loadAsync(USER).ok)
        local info = infoOf(ahead.playerData)
        expect.truthy(info.loaded ~= nil and info.lastOwnerWrite ~= nil, "both stamps")
        expect.equal((info.loaded or 0) - (info.lastOwnerWrite or 0), info.awaySeconds)
        expect.equal(info.awaySeconds, 600, "the service's gap, not the hour between the servers")
        expect.truthy((info.lastOwnerWrite or 0) >= released, "the release is the last owner write")
        release(ahead.playerData)

        world.advance(300)
        local behind = createCoinsGame(skewed(world, -HOUR), "c")
        expect.truthy(behind.playerData.loadAsync(USER).ok)
        expect.equal(infoOf(behind.playerData).awaySeconds, 300, "and an hour behind")
    end)

    spec.test("a deposit while the player is away does not shorten the time away", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        expect.truthy(a.playerData.loadAsync(USER).ok)
        world.advance(30)
        release(a.playerData)
        world.advance(400)
        local entry: InboxTypes.Delivery = {
            from = "player/u1001",
            to = "player/u1234567890",
            seq = 1,
            operation = "Coins.receiveGift",
            args = { id = "g1", amount = 5 },
            amounts = { coins = 5 },
        }
        local limits: InboxTypes.Limits = { inboxMaxEntries = 3, inboxMaxPerSender = 2, outboxMaxEntries = 20 }
        local place = { store = STORE, key = KEY }
        expect.equal(deposit(world.server("sender"), place, entry, limits), "Delivered")
        world.advance(200)
        local b = createCoinsGame(world, "b")
        expect.truthy(b.playerData.loadAsync(USER).ok)
        expect.equal(infoOf(b.playerData).awaySeconds, 600, "from the release, not from the deposit")
    end)

    spec.test("after a crash the time away is over by one renewal period at most, never under", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        expect.truthy(a.playerData.loadAsync(USER).ok)
        world.advance(SessionFormat.RENEW_PERIOD_SECONDS * 3 + 4)
        local crashedAt = (infoOf(a.playerData).loaded or 0) + SessionFormat.RENEW_PERIOD_SECONDS * 3 + 4
        world.stop("a")
        local b = createCoinsGame(world, "b")
        local result = b.startLoad(USER)
        world.advance(120)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "taken over")
        local info = infoOf(b.playerData)
        local gap = (info.loaded or 0) - crashedAt
        local away = info.awaySeconds or -1
        expect.truthy(away >= gap, `never under: {away} for a gap of {gap}`)
        expect.truthy(away <= gap + SessionFormat.RENEW_PERIOD_SECONDS, `over by a renewal at most: {away}, {gap}`)
    end)

    spec.test("a tool's quiet session neither counts nor shortens the time away", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        expect.truthy(a.playerData.loadAsync(USER).ok)
        world.advance(30)
        release(a.playerData)
        world.advance(100)
        local tool = createCoinsGame(world, "tool")
        expect.truthy(tool.playerData.loadAsync(USER, nil, "quiet").ok)
        expect.equal(infoOf(tool.playerData).awaySeconds, nil, "a tool has no time away")
        world.advance(50)
        expect.equal(tool.playerData.saveAsync(USER), "Saved")
        release(tool.playerData)
        world.advance(50)
        local b = createCoinsGame(world, "b")
        expect.truthy(b.playerData.loadAsync(USER).ok)
        local info = infoOf(b.playerData)
        expect.equal(info.sessions, 2, "the tool's session does not count")
        expect.equal(info.awaySeconds, 200, "from the player's release")
    end)

    spec.test(
        "an acquisition that landed and was reported as an error counts once, with its time away",
        function(expect)
            local world = createMemoryWorld()
            local a = createCoinsGame(world, "a")
            expect.truthy(a.playerData.loadAsync(USER).ok)
            world.advance(30)
            release(a.playerData)
            world.advance(90)
            local b = createCoinsGame(world, "b")
            world.failNext("UpdateAsync", KEY, "after")
            local result = b.startLoad(USER)
            expect.equal(result(), nil, "the first attempt raised")
            world.advance(1)
            local loaded = result()
            expect.truthy(loaded ~= nil and loaded.ok, "the retry found itself owner")
            local info = infoOf(b.playerData)
            expect.equal(info.sessions, 2)
            expect.equal(info.awaySeconds, 90, "the stamp of the write that landed")
        end
    )
end
