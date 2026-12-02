-- The outcomes of a save and what they do to the lease (design 7.3, 8), on the simulated
-- services: a save that fails, one that lands and raises, a release that lands and raises, a
-- session that was taken, the shutdown, and the renewal that reuses the stored form (E10).
-- session that was taken, and the shutdown.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local stableEncode = require("../../../bench/fakes/stableEncode")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

type Point = { x: number, y: number }

-- What the key holds: the data as the bytes a data store would keep, and the counters of its owner.
local function storedRecord(world: TestingTypes.MemoryWorld): (string, number, number)
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    local last = if meta then asTable(meta.lastSession) else nil
    local renewCount = if owner and type(owner.renewCount) == "number" then owner.renewCount else -1
    local revision = if last and type(last.revision) == "number" then last.revision else -1
    return stableEncode(if record then record.data else nil), renewCount, revision
end

return function(spec: SpecTypes.Spec)
    spec.test("a renewal with nothing changed runs no codec and no check, and writes the same data", function(expect)
        local world = createMemoryWorld()
        local playerData = createPlayerData({
            services = world.server("job-a"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
            freezeValues = true,
        })
        local encodes, decodes, checks = 0, 0, 0
        local origin: Point = { x = 0, y = 0 }
        local position = playerData.slice({
            key = "position",
            default = origin,
            validate = function(value: unknown): boolean
                checks += 1
                return type(value) == "table"
            end,
            codec = {
                encode = function(point: Point): unknown
                    encodes += 1
                    return `{point.x};{point.y}`
                end,
                decode = function(stored: unknown): Point
                    decodes += 1
                    local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                    return { x = tonumber(x) or 0, y = tonumber(y) or 0 }
                end,
            },
        })
        local outcomes: { string } = {}
        playerData.signals.saved.connect(function(_, outcome: string)
            table.insert(outcomes, outcome)
        end)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        position.update(USER_ID, function(_: Point): Point?
            return { x = 3, y = -4 }
        end)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        local data, renewCount, revision = storedRecord(world)
        expect.truthy(string.find(data, "3;-4", 1, true) ~= nil, data)
        local encoded, decoded, checked = encodes, decodes, checks

        -- Three renewal periods with nothing changed.
        world.advance(32)
        local dataAfter, renewCountAfter, revisionAfter = storedRecord(world)
        expect.equal(#outcomes, 4, "the save, then three renewals")
        expect.equal(renewCountAfter, renewCount + 3, "each renewal is a write: the counter is its sign of life")
        expect.equal(revisionAfter, revision + 3)
        expect.equal(dataAfter, data, "the same data bytes")
        expect.equal(encodes, encoded, "no codec ran")
        expect.equal(decodes, decoded)
        expect.equal(checks, checked, "no slice was checked again")

        -- A change is encoded once, by the next write, and then reused in turn.
        position.update(USER_ID, function(point: Point): Point?
            return { x = point.x + 1, y = point.y }
        end)
        world.advance(22)
        expect.equal(encodes, encoded + 2, "encoded by the check of the edit, then once by the next write")
        expect.truthy(string.find(storedRecord(world), "4;-4", 1, true) ~= nil)
    end)

    spec.test("each write is counted as empty, changed or a release", function(expect)
        local world = createMemoryWorld()
        local playerData = createPlayerData({
            services = world.server("job-a"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
            freezeValues = true,
        })
        local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
        local loaded = playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        local counts = world.counts
        local function seen(): (number, number, number, number)
            return counts["saves.empty"] or 0,
                counts["saves.changed"] or 0,
                counts["saves.release"] or 0,
                counts["saves.asked"] or 0
        end
        local empty0, changed0, release0, asked0 = seen()
        coins.update(USER_ID, function(_: { balance: number }): { balance: number }?
            return { balance = 5 }
        end)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        local empty1, changed1, _, asked1 = seen()
        expect.equal(asked1, asked0 + 1, "a save asked for that carries the change")
        expect.equal(changed1, changed0)
        expect.equal(empty1, empty0)

        -- Two renewal periods with nothing changed.
        world.advance(22)
        local empty2, changed2 = seen()
        expect.equal(empty2, empty1 + 2, "two renewals that change nothing")
        expect.equal(changed2, changed1)

        -- A change, carried by the next renewal.
        coins.update(USER_ID, function(_: { balance: number }): { balance: number }?
            return { balance = 6 }
        end)
        world.advance(11)
        local _, changed3 = seen()
        expect.equal(changed3, changed2 + 1, "a renewal that carries a change")

        if loaded.ok then
            expect.equal(playerData.releaseAsync(loaded.value), "Saved")
        end
        local _, _, release3 = seen()
        expect.equal(release3, release0 + 1)
    end)

    spec.test("the stored form of a write that was not confirmed is not kept", function(expect)
        local world = createMemoryWorld()
        local playerData = createPlayerData({
            services = world.server("job-a"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
            freezeValues = true,
        })
        local encodes = 0
        local level = playerData.slice({
            key = "level",
            default = { reached = 1 },
            codec = {
                encode = function(value: { reached: number }): unknown
                    encodes += 1
                    return value.reached
                end,
                decode = function(stored: unknown): { reached: number }
                    return { reached = tonumber(stored) or 1 }
                end,
            },
        })
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        level.update(USER_ID, function(_): { reached: number }?
            return { reached = 2 }
        end)
        local before = encodes
        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(playerData.saveAsync(USER_ID), "Unknown")
        expect.equal(encodes, before + 1)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(encodes, before + 2, "the retry encodes again: only a confirmed write leaves its form")
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(encodes, before + 2, "and from then on it is reused")
    end)

    spec.test("a failed save stops value moving until a save lands, and the player keeps playing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 30)
        local answers: { boolean } = {}
        game.playerData.signals.canMoveValueChanged.connect(function(_, open: boolean)
            table.insert(answers, open)
        end)

        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(game.playerData.saveAsync(USER_ID), "Unknown", "an internal error may follow a commit")
        expect.equal(game.playerData.canMoveValue(USER_ID), false)
        local spent = game.playerData.apply(USER_ID, game.spend, 5)
        expect.equal(if spent.ok then "ok" else spent.reason, "NotConfirmed", "value does not leave")
        local earned = game.playerData.apply(USER_ID, game.earn, 5)
        expect.truthy(earned.ok, "value still comes in")

        world.advance(2)
        expect.equal(game.playerData.canMoveValue(USER_ID), true, "the retry landed one second later")
        expect.equal(answers, { false, true })
        expect.truthy(game.playerData.apply(USER_ID, game.spend, 5).ok)
    end)

    spec.test("a save that landed and raised is resolved as saved by the next one", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        local resolved: { string } = {}
        game.playerData.signals.saveResolved.connect(function(_, revision: number, outcome: string)
            table.insert(resolved, `{revision} {outcome}`)
        end)
        world.failNext("UpdateAsync", KEY, "after")
        expect.equal(game.playerData.saveAsync(USER_ID), "Unknown")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(resolved, { "1 Saved" }, "the key held its own revision (E1)")

        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(game.playerData.saveAsync(USER_ID), "Unknown")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(resolved, { "1 Saved", "3 Failed" }, "a write that never landed is told apart")

        -- A record gets a few saves on request a minute (E6): the next ones are of another minute.
        world.advance(60)
        -- Two unknown saves in a row, the second landed: the first can no longer be told.
        world.failNext("UpdateAsync", KEY, "before")
        world.failNext("UpdateAsync", KEY, "after")
        expect.equal(game.playerData.saveAsync(USER_ID), "Unknown")
        expect.equal(game.playerData.saveAsync(USER_ID), "Unknown")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(resolved, { "1 Saved", "3 Failed", "11 Unknown", "12 Saved" }, "saved is never claimed for it")
    end)

    spec.test("the lease runs out by the clock when no save lands", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 30)
        -- No thread of this server runs: only the clock moves.
        world.freeze("job-a")
        world.advance(24)
        expect.equal(game.playerData.canMoveValue(USER_ID), true)
        world.advance(2)
        expect.equal(game.playerData.canMoveValue(USER_ID), false, "5 s before the 30 s of the lease")
    end)

    spec.test("an outage stops value moving and kicks nobody; the first save after it lets it move", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        local lost = 0
        game.playerData.signals.sessionLost.connect(function()
            lost += 1
        end)
        world.setOutage(true)
        world.advance(300)
        expect.equal(game.playerData.canMoveValue(USER_ID), false)
        expect.truthy(game.playerData.apply(USER_ID, game.earn, 9).ok, "the player keeps playing")
        expect.equal(lost, 0)
        world.setOutage(false)
        world.advance(11)
        expect.equal(game.playerData.canMoveValue(USER_ID), true)
        local record = asTable(world.stored(STORE, KEY))
        expect.equal(if record then record.data else nil, { coins = { balance = 9 } })
    end)

    spec.test("a release that landed and raised is recognised by its retry", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local loaded = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 4)
        local released: { string } = {}
        game.playerData.signals.released.connect(function(_, how: string)
            table.insert(released, how)
        end)
        world.failNext("UpdateAsync", KEY, "after")
        local outcome: { value: string? } = {}
        world.server("job-helper").tasks.spawn(function()
            if loaded.ok then
                outcome.value = game.playerData.releaseAsync(loaded.value)
            end
        end)
        expect.equal(outcome.value, nil, "the first try raised")
        expect.equal(game.playerData.canMoveValue(USER_ID), false, "value cannot move while releasing")
        world.advance(2)
        expect.equal(outcome.value, "Saved")
        expect.equal(released, { "Saved" })
    end)

    spec.test("a plug-in is told whether the save that answered wrote the record", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local told: { string } = {}
        game.playerData.host.register({
            name = "spec-written",
            zones = {},
            afterSave = function(_, outcome: string, _, save: PlayerDataTypes.SaveContext)
                table.insert(told, `{outcome} {if save.written then "written" else "not written"}`)
            end,
        })
        local loaded = game.playerData.loadAsync(USER_ID)
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        -- The release lands and raises; its retry finds it in the key and writes nothing.
        world.failNext("UpdateAsync", KEY, "after")
        world.server("job-helper").tasks.spawn(function()
            if loaded.ok then
                game.playerData.releaseAsync(loaded.value)
            end
        end)
        world.advance(2)
        expect.equal(told, { "Saved written", "Unknown not written", "Saved not written" })
    end)

    spec.test("a session whose record was taken writes nothing and is told so", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 4)
        game.playerData.saveAsync(USER_ID)
        -- Another server took the record and released it: the lock is absent, not ours (P1).
        local record = asTable(world.stored(STORE, KEY))
        local meta = if record then asTable(record.meta) else nil
        if record ~= nil and meta ~= nil then
            meta.owner = { epoch = 2, renewCount = 1 }
            world.put(STORE, KEY, record)
        end
        local before = world.stored(STORE, KEY)
        game.playerData.apply(USER_ID, game.earn, 100)
        expect.equal(game.playerData.saveAsync(USER_ID), "NotOwned")
        expect.equal(world.stored(STORE, KEY), before, "nothing was written")
        expect.equal(game.balance(USER_ID), nil, "the session ended")
    end)

    spec.test("with a fresh read before each write, a lost session is seen without a write", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a", true)
        game.playerData.loadAsync(USER_ID)
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved", "the option changes no outcome")
        local record = asTable(world.stored(STORE, KEY))
        local meta = if record then asTable(record.meta) else nil
        if record ~= nil and meta ~= nil then
            meta.owner = { sessionId = "job-b#1", epoch = 2, renewCount = 0 }
            world.put(STORE, KEY, record)
        end
        -- A write would raise and leave the outcome unknown: the fresh read decides before it.
        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(game.playerData.saveAsync(USER_ID), "NotOwned")
    end)

    spec.test("the shutdown releases every session and refuses new loads", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.loadAsync(2345678901)
        game.playerData.apply(USER_ID, game.earn, 8)
        world.close("job-a")
        expect.equal(game.balance(USER_ID), nil)
        expect.equal(game.balance(2345678901), nil)
        local record = asTable(world.stored(STORE, KEY))
        local meta = if record then asTable(record.meta) else nil
        local owner = if meta then asTable(meta.owner) else nil
        expect.equal(if owner then owner.sessionId else "missing", nil, "the lock is gone")
        expect.equal(if record then record.data else nil, { coins = { balance = 8 } }, "with the data, in one write")
        local late = game.playerData.loadAsync(USER_ID)
        expect.equal(if late.ok then "ok" else late.reason, "Closing")
    end)
end
