-- The versions of a record and its restore (requirement X2, design 32.8): the versions listed
-- oldest first, one per hour; a restore of the version current at a time through a quiet load and
-- a release, which keeps the zones of now, never takes a record any server holds, never brings
-- back an erased player unless told, and refuses while value is on its way.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890
local HOUR = 3600

-- Plays one visit: loads, earns, releases.
local function visit(game: createCoinsGame.CoinsGame, amount: number)
    local loaded = game.playerData.loadAsync(USER_ID)
    assert(loaded.ok, "loaded")
    game.playerData.apply(USER_ID, game.earn, amount)
    assert(game.playerData.releaseAsync(loaded.value) == "Saved", "released")
end

local function firstVersion(playerData: PlayerDataTypes.PlayerData): number
    local listed = playerData.listVersionsAsync(USER_ID)
    assert(listed.ok, "listed")
    return listed.value[1].createdMs
end

return function(spec: SpecTypes.Spec)
    spec.test("the versions are listed by hour, and a restore brings one back with the zones of now", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local starter = game.coins.action({
            name = "Coins.starter",
            marker = function(): string
                return "Starter"
            end,
            run = function(data)
                return { balance = data.balance + 100 }, nil
            end,
        })
        visit(game, 40)
        world.advance(2 * HOUR)
        local loaded = game.playerData.loadAsync(USER_ID)
        assert(loaded.ok, "loaded again")
        expect.truthy(game.playerData.apply(USER_ID, starter).ok, "granted")
        expect.equal(game.playerData.releaseAsync(loaded.value), "Saved")

        local listed = game.playerData.listVersionsAsync(USER_ID)
        assert(listed.ok, "listed")
        expect.equal(#listed.value, 2, "one version per hour that saw a write")
        expect.truthy(listed.value[1].createdMs < listed.value[2].createdMs, "oldest first")
        expect.equal(listed.value[1].deleted, false)
        local later = game.playerData.listVersionsAsync(USER_ID, listed.value[2].createdMs)
        expect.equal(later.ok and #later.value, 1, "from a time on")

        local changes: { string } = {}
        game.coins.changed(function(_id, new, old)
            table.insert(changes, `{old.balance}->{new.balance}`)
        end)
        expect.equal(game.playerData.restoreAsync(USER_ID, listed.value[1].createdMs), { ok = true, value = "Saved" })
        expect.equal(changes, { "140->40" }, "changed fired, as for a reset")
        expect.equal(game.playerData.sessionOf(USER_ID), nil, "released at once")
        expect.equal(world.counts["records.restored"], 1)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded after the restore")
        expect.equal(game.balance(USER_ID), 40, "the old balance")
        local info = game.playerData.info(USER_ID)
        expect.equal(info and info.sessions, 3, "the quiet load of the restore counts no session (A31)")
        expect.equal(info and info.isNew, false)
        local again = game.playerData.apply(USER_ID, starter)
        expect.equal(again, { ok = false, reason = "Duplicate", detail = "Starter" }, "the markers of now stay")
        expect.equal(world.failures, {})
    end)

    spec.test("a record held here or on a live server is never taken", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        visit(game, 40)
        local at = firstVersion(game.playerData)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "held on job-a")
        local here = game.playerData.restoreAsync(USER_ID, at)
        expect.equal(here.ok == false and here.reason, "Held", "held here: released first")

        local admin = createCoinsGame(world, "job-b")
        local refused: unknown = nil
        coroutine.wrap(function()
            refused = admin.playerData.restoreAsync(USER_ID, at)
        end)()
        world.advance(120)
        expect.equal(refused, { ok = false, reason = "Held" }, "a live holder keeps it")
        expect.equal(world.counts["records.restored"], nil)
    end)

    spec.test("an erased key is restored only when the operator says the player was not erased", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local before = game.playerData.restoreAsync(USER_ID, 1)
        expect.equal(before.ok == false and before.reason, "Invalid", "no version at that time")
        visit(game, 40)
        local at = firstVersion(game.playerData)
        world.advance(2 * HOUR)
        expect.equal(game.playerData.eraseAsync(USER_ID), { ok = true, value = nil })
        local listed = game.playerData.listVersionsAsync(USER_ID)
        assert(listed.ok, "listed")
        expect.equal(#listed.value, 3, "the visit, the erasure mark, and the removal")
        expect.equal(listed.value[3].deleted, true, "the removal left a deleted version")

        local refused = game.playerData.restoreAsync(USER_ID, at)
        expect.equal(refused.ok == false and refused.reason, "Erased", "an absent key may be an erasure")
        local stated = game.playerData.restoreAsync(USER_ID, at, { notErased = true })
        expect.equal(stated, { ok = true, value = "Saved" }, "the operator stated it")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.balance(USER_ID), 40)
    end)

    spec.test("value on its way refuses the restore, and the record is released untouched", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        visit(game, 40)
        local at = firstVersion(game.playerData)
        world.advance(2 * HOUR)
        visit(game, 10)
        local name = game.playerData.nameOf(USER_ID)
        local stored = world.stored(name.store, name.key) :: { meta: { [string]: unknown } } -- a record the library wrote
        stored.meta.outbox = { ["1"] = { amount = 5 } }
        world.put(name.store, name.key, stored)
        local busy = game.playerData.restoreAsync(USER_ID, at)
        expect.equal(busy.ok == false and busy.reason, "Busy")
        expect.equal(game.playerData.sessionOf(USER_ID), nil, "released")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.balance(USER_ID), 50, "nothing restored")
    end)

    spec.test("a storage with no versions, a read that fails, and wrong arguments", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        visit(game, 40)
        local at = firstVersion(game.playerData)
        local name = game.playerData.nameOf(USER_ID)
        world.failNext("GetVersionAtTimeAsync", name.key, "before")
        local failed = game.playerData.restoreAsync(USER_ID, at)
        expect.equal(failed.ok == false and failed.reason, "ReadFailed")

        local services = world.server("job-c")
        services.dataStores = { get = services.dataStores.get, getFresh = services.dataStores.getFresh }
        local bare = createPlayerData({ services = services, game = "spec", dataVersion = 1, environment = "test" })
        bare.slice({ key = "coins", default = { balance = 0 } })
        local listed = bare.listVersionsAsync(USER_ID)
        expect.equal(listed.ok == false and listed.reason, "ReadFailed")
        local restored = bare.restoreAsync(USER_ID, at)
        expect.equal(restored.ok == false and restored.reason, "ReadFailed")

        expect.fails(function()
            game.playerData.restoreAsync(USER_ID, 0 / 0)
        end)
        expect.fails(function()
            game.playerData.listVersionsAsync(1.5)
        end)
    end)
end
