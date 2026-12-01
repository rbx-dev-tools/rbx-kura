-- Reset and erasure of one record (requirements A28, X5, design 31.9): a reset sets every slice
-- back to its default through the session that holds the record, or through a quiet load of a
-- record nobody holds, and is refused while another server holds it; an erasure fences the
-- record and removes its key, and fences a session elsewhere.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a record held here is reset through its session, fires changed and is saved", function(expect)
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
        local changes: { string } = {}
        game.coins.changed(function(_id, new, old, operation)
            table.insert(changes, `{old.balance}->{new.balance} {operation or "reset"}`)
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.truthy(game.playerData.apply(USER_ID, starter).ok, "granted")
        expect.equal(game.playerData.resetAsync(USER_ID), { ok = true, value = "Saved" })
        expect.equal(game.balance(USER_ID), 0, "back to the default")
        expect.equal(changes, { "0->100 Coins.starter", "100->0 reset" })
        local again = game.playerData.apply(USER_ID, starter)
        expect.equal(again, { ok = false, reason = "Duplicate", detail = "Starter" }, "the markers stay")
        expect.equal(world.counts["records.reset"], 1)
        expect.equal(world.failures, {}, "no value check raised: a reset is no update")
    end)

    spec.test("a record nobody holds is reset by a quiet load, and one held elsewhere is refused", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local loaded = game.playerData.loadAsync(USER_ID)
        assert(loaded.ok, "loaded")
        game.playerData.apply(USER_ID, game.earn, 40)

        local admin = createCoinsGame(world, "job-b")
        local refused: unknown = nil
        coroutine.wrap(function()
            refused = admin.playerData.resetAsync(USER_ID)
        end)()
        world.advance(120)
        expect.equal(refused, { ok = false, reason = "Held" }, "a server with the player keeps it")
        expect.equal(game.balance(USER_ID), 40)

        expect.equal(game.playerData.releaseAsync(loaded.value), "Saved")
        expect.equal(admin.playerData.resetAsync(USER_ID), { ok = true, value = "Saved" })
        expect.equal(admin.playerData.sessionOf(USER_ID), nil, "given back at once")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded again")
        expect.equal(game.balance(USER_ID), 0, "the reset was saved")
    end)

    spec.test(
        "an erased record is released here, fenced and removed, and a visit after it starts again",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
            game.playerData.apply(USER_ID, game.earn, 25)
            local name = game.playerData.nameOf(USER_ID)
            expect.equal(game.playerData.eraseAsync(USER_ID), { ok = true, value = nil })
            expect.equal(world.stored(name.store, name.key), nil, "the key is gone")
            expect.equal(game.playerData.sessionOf(USER_ID), nil, "released first")
            expect.equal(world.counts["records.erased"], 1)
            expect.equal(game.playerData.eraseAsync(USER_ID), { ok = true, value = nil }, "again: nothing to do")
            expect.truthy(game.playerData.loadAsync(USER_ID).ok, "a later visit starts again")
            expect.equal(game.balance(USER_ID), 0)
        end
    )

    spec.test("an erasure waits for a crashed holder and never takes a record from a live one", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        expect.truthy(holder.playerData.loadAsync(USER_ID).ok, "held on job-a")
        local name = holder.playerData.nameOf(USER_ID)
        local admin = createCoinsGame(world, "job-b")
        local live: unknown = nil
        coroutine.wrap(function()
            live = admin.playerData.eraseAsync(USER_ID)
        end)()
        world.advance(120)
        expect.equal(live, { ok = false, reason = "Held" }, "a live holder keeps it")
        expect.truthy(world.stored(name.store, name.key) ~= nil, "nothing removed")

        world.stop("job-a")
        local erased: unknown = nil
        coroutine.wrap(function()
            erased = admin.playerData.eraseAsync(USER_ID)
        end)()
        world.advance(120)
        expect.equal(erased, { ok = true, value = nil }, "taken once the crashed holder stayed still")
        expect.equal(world.stored(name.store, name.key), nil)
    end)

    spec.test("an id that names no record raises", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        expect.fails(function()
            game.playerData.eraseAsync(1.5)
        end)
    end)
end
