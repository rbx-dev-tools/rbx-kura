-- A teleport through the library (requirement E9, design 23.1), on the simulated services: the
-- player is sent only once the record is saved and released, and every other outcome leaves the
-- player with a session on this server and nothing lost.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

type Result = PlayerDataTypes.Result<nil>

-- The session id that owns the key, nil when the record is free, and the balance it holds.
local function storedOwner(world: TestingTypes.MemoryWorld): (string?, number?)
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    local data = if record then asTable(record.data) else nil
    local coins = if data then asTable(data.coins) else nil
    local sessionId = if owner and type(owner.sessionId) == "string" then owner.sessionId else nil
    local balance = if coins and type(coins.balance) == "number" then coins.balance else nil
    return sessionId, balance
end

local function reasonOf(result: Result?): string
    if result == nil then
        return "pending"
    end
    return if result.ok then "ok" else result.reason
end

-- A world whose servers raise `message` at their next UpdateAsync, once, when `arm` was called:
-- the memory world only fails a call with an error that may have landed.
local function withRefusal(world: TestingTypes.MemoryWorld, message: string): (TestingTypes.MemoryWorld, () -> ())
    local armed = false
    local wrapped = table.clone(world)
    wrapped.server = function(jobId: string): ServiceTypes.Services
        local services = world.server(jobId)
        local get = services.dataStores.get
        services.dataStores.get = function(name: string): ServiceTypes.DataStore
            local store = get(name)
            return {
                UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform)
                    if armed then
                        armed = false
                        error(message, 0)
                    end
                    return store:UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
            }
        end
        return services
    end
    return wrapped, function()
        armed = true
    end
end

-- What the game heard of its sessions, in order.
local function listen(playerData: PlayerDataTypes.PlayerData): { string }
    local heard: { string } = {}
    playerData.signals.loaded.connect(function()
        table.insert(heard, "loaded")
    end)
    playerData.signals.released.connect(function(_, how: string)
        table.insert(heard, `released {how}`)
    end)
    playerData.signals.sessionLost.connect(function()
        table.insert(heard, "lost")
    end)
    return heard
end

return function(spec: SpecTypes.Spec)
    spec.test("the player is sent once the record is saved and released, and never before", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local other = createCoinsGame(world, "job-b")
        local heard = listen(game.playerData)
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 12)

        local sends = 0
        local result = game.playerData.teleportAsync(USER_ID, function()
            sends += 1
            local owner, balance = storedOwner(world)
            expect.equal(owner, nil, "the record is free when the teleport is called")
            expect.equal(balance, 12, "with everything saved, in the same write")
            -- Between the release and the teleport nothing can change: no session is held.
            local late = game.playerData.apply(USER_ID, game.earn, 1)
            expect.equal(if late.ok then "ok" else late.reason, "NotLoaded")
            expect.equal(game.playerData.sessionOf(USER_ID), nil)
        end)
        expect.equal(reasonOf(result), "ok")
        expect.equal(sends, 1)
        expect.equal(heard, { "loaded", "released Saved" })

        -- The destination finds the record free: its load returns inside the call.
        local arrived = other.playerData.loadAsync(USER_ID)
        expect.truthy(arrived.ok, "the destination loads with no wait")
        expect.equal(other.balance(USER_ID), 12)
        expect.equal(#world.failures, 0)
    end)

    spec.test("a save that cannot have landed cancels the teleport, and the session goes on", function(expect)
        local world, arm = withRefusal(createMemoryWorld(), "304: UpdateAsync request dropped. Request was throttled.")
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game.playerData)
        local loaded = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 12)
        local owner = storedOwner(world)

        arm()
        local sends = 0
        local result = game.playerData.teleportAsync(USER_ID, function()
            sends += 1
        end)
        expect.equal(reasonOf(result), "SaveFailed")
        expect.equal(sends, 0, "the player is not sent")
        expect.equal(game.playerData.sessionOf(USER_ID), if loaded.ok then loaded.value else nil, "the same session")
        expect.equal(game.playerData.canMoveValue(USER_ID), false, "value cannot move after a failed save")
        expect.truthy(game.playerData.apply(USER_ID, game.earn, 3).ok, "and the player keeps playing")

        -- The retry waits out the pause a throttle code of the server asks for (E3).
        world.advance(8)
        expect.equal(game.playerData.canMoveValue(USER_ID), true, "value can move again with the next confirmed save")
        local ownerAfter, balance = storedOwner(world)
        expect.equal(ownerAfter, owner, "the record never left this session")
        expect.equal(balance, 15)
        expect.equal(heard, { "loaded" })
    end)

    spec.test(
        "an unknown save that had not landed: read-only until the next write, then the same session",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            local heard = listen(game.playerData)
            local loaded = game.playerData.loadAsync(USER_ID)
            game.playerData.apply(USER_ID, game.earn, 12)

            world.failNext("UpdateAsync", KEY, "before")
            local sends = 0
            local result = game.playerData.teleportAsync(USER_ID, function()
                sends += 1
            end)
            expect.equal(reasonOf(result), "SaveUnknown")
            expect.equal(sends, 0, "the player is not sent")
            local early = game.playerData.apply(USER_ID, game.earn, 1)
            expect.equal(if early.ok then "ok" else early.reason, "Releasing", "read-only while nobody knows")
            expect.equal(game.playerData.canMoveValue(USER_ID), false)

            world.advance(2)
            expect.equal(
                game.playerData.sessionOf(USER_ID),
                if loaded.ok then loaded.value else nil,
                "the same session"
            )
            expect.truthy(game.playerData.apply(USER_ID, game.earn, 1).ok, "held again")
            expect.equal(game.playerData.canMoveValue(USER_ID), true)
            expect.equal(heard, { "loaded" }, "nothing was released, nothing loaded again")
            expect.equal(game.balance(USER_ID), 13)
        end
    )

    spec.test("an unknown save that had landed: the record is loaded again here, with everything", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game.playerData)
        local resolved: { string } = {}
        game.playerData.signals.saveResolved.connect(function(_, revision: number, outcome: string)
            table.insert(resolved, `{revision} {outcome}`)
        end)
        local loaded = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 12)

        world.failNext("UpdateAsync", KEY, "after")
        local sends = 0
        local result = game.playerData.teleportAsync(USER_ID, function()
            sends += 1
        end)
        expect.equal(reasonOf(result), "SaveUnknown")
        expect.equal(storedOwner(world), nil, "the release is in the key, and nobody knows yet")
        local early = game.playerData.apply(USER_ID, game.earn, 1)
        expect.equal(if early.ok then "ok" else early.reason, "Releasing", "so nothing may change meanwhile")

        world.advance(2)
        expect.equal(sends, 0, "the teleport stays cancelled")
        expect.equal(heard, { "loaded", "released Saved", "loaded" })
        expect.equal(resolved, { "1 Saved" }, "the next write recognised the release as its own")
        local again = game.playerData.sessionOf(USER_ID)
        expect.truthy(again ~= nil and loaded.ok and again ~= loaded.value, "a new session of the same record")
        expect.equal(game.balance(USER_ID), 12, "nothing lost, nothing written twice")
        local owner = storedOwner(world)
        expect.equal(owner, if again then again.sessionId else "none")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a teleport that raises after the release loads the record again here", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game.playerData)
        local loaded = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 12)

        local result = game.playerData.teleportAsync(USER_ID, function()
            error("the place is closed", 0)
        end)
        expect.equal(reasonOf(result), "SendFailed")
        local detail = if result.ok then "" else tostring(result.detail)
        expect.truthy(string.find(detail, "the place is closed", 1, true) ~= nil, detail)
        expect.equal(heard, { "loaded", "released Saved", "loaded" })
        local again = game.playerData.sessionOf(USER_ID)
        expect.truthy(again ~= nil and loaded.ok and again ~= loaded.value, "a new session")
        expect.equal(game.balance(USER_ID), 12)
        expect.truthy(game.playerData.apply(USER_ID, game.spend, 2).ok, "value can move: the record was free")
    end)

    spec.test("a record that cannot be loaded again leaves no session, and says so", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game.playerData)
        game.playerData.loadAsync(USER_ID)

        local result = game.playerData.teleportAsync(USER_ID, function()
            world.put(STORE, KEY, { format = 99 })
            error("the place is closed", 0)
        end)
        expect.equal(reasonOf(result), "ReloadFailed")
        expect.equal(heard, { "loaded", "released Saved", "lost" })
        expect.equal(game.playerData.sessionOf(USER_ID), nil)
        expect.equal(world.counts["teleport.reloadFailed"], 1)
    end)

    spec.test("nothing is loaded again for a player who left meanwhile", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game.playerData)
        game.playerData.loadAsync(USER_ID)
        local gone = false
        world.failNext("UpdateAsync", KEY, "after")
        local result = game.playerData.teleportAsync(USER_ID, function() end, function(): boolean
            return gone
        end)
        expect.equal(reasonOf(result), "SaveUnknown")
        gone = true
        world.advance(2)
        expect.equal(heard, { "loaded", "released Saved" }, "released, and not loaded again")
        expect.equal(storedOwner(world), nil, "the record stays free")
    end)

    spec.test("a teleport is refused with no session, during another one, and at the shutdown", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local function send() end
        expect.equal(reasonOf(game.playerData.teleportAsync(USER_ID, send)), "NotLoaded")

        game.playerData.loadAsync(USER_ID)
        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(reasonOf(game.playerData.teleportAsync(USER_ID, send)), "SaveUnknown")
        expect.equal(reasonOf(game.playerData.teleportAsync(USER_ID, send)), "Releasing", "one at a time")

        world.close("job-a")
        expect.equal(storedOwner(world), nil, "the shutdown releases a session whose teleport is not settled")
        expect.equal(reasonOf(game.playerData.teleportAsync(USER_ID, send)), "NotLoaded")
        local second = createCoinsGame(world, "job-c")
        second.playerData.loadAsync(USER_ID)
        world.close("job-c")
        expect.equal(reasonOf(second.playerData.teleportAsync(USER_ID, send)), "NotLoaded")
    end)

    spec.test(
        "a release asked for while a teleport is unsettled takes the record, and nothing is loaded again",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            local heard = listen(game.playerData)
            local loaded = game.playerData.loadAsync(USER_ID)
            game.playerData.apply(USER_ID, game.earn, 7)
            world.failNext("UpdateAsync", KEY, "after")
            expect.equal(reasonOf(game.playerData.teleportAsync(USER_ID, function() end)), "SaveUnknown")
            if loaded.ok then
                expect.equal(game.playerData.releaseAsync(loaded.value), "Saved", "it finds its own release in the key")
            end
            world.advance(5)
            expect.equal(heard, { "loaded", "released Saved" })
            local owner, balance = storedOwner(world)
            expect.equal(owner, nil)
            expect.equal(balance, 7)
        end
    )

    spec.test(
        "a teleport asked for during a save waits for it, and the save does not reopen the session",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            game.playerData.loadAsync(USER_ID)
            game.playerData.apply(USER_ID, game.earn, 4)
            -- The periodic save fails once, so its retry is in the lane's future when the teleport comes.
            world.failNext("UpdateAsync", KEY, "before")
            world.advance(10)
            local sends = 0
            local result = game.playerData.teleportAsync(USER_ID, function()
                sends += 1
            end)
            expect.equal(reasonOf(result), "ok")
            expect.equal(sends, 1)
            local owner, balance = storedOwner(world)
            expect.equal(owner, nil)
            expect.equal(balance, 4)
        end
    )
end
