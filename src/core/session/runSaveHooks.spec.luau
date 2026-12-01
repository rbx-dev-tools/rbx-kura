-- The hooks before each save of a record (requirement A27, design 31.8): they run while the
-- session is held, so what they change goes through the normal calls and fires `changed`, and
-- the save carries it; `last` says the save ends the session. A slice's `beforeSave` collector
-- fires `changed` for what it replaces.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890

type Seen = { id: number | string, last: boolean }

return function(spec: SpecTypes.Spec)
    spec.test("a hook runs before each save, and what it applies is in that save", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local seen: { Seen } = {}
        local changes: { string } = {}
        game.coins.changed(function(_id, new, old, operation)
            table.insert(changes, `{old.balance}->{new.balance} {operation or "update"}`)
        end)
        game.playerData.beforeSave(function(id, last)
            table.insert(seen, { id = id, last = last })
            local applied = game.playerData.apply(id, game.earn, 1)
            assert(applied.ok, "a hook's change is accepted while the session is held")
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(seen, { { id = USER_ID, last = false } })
        world.advance(60)
        local periodic = #seen
        expect.truthy(periodic >= 2, "the periodic saves run it too")
        local session = game.playerData.sessionOf(USER_ID)
        assert(session ~= nil, "held")
        expect.equal(game.playerData.releaseAsync(session), "Saved")
        expect.equal(#seen, periodic + 1, "once for the release")
        expect.equal(seen[#seen], { id = USER_ID, last = true }, "the release is the last save")
        expect.equal(seen[periodic], { id = USER_ID, last = false })
        expect.equal(changes[#seen], `{#seen - 1}->{#seen} Coins.earn`, "each run changed the coins")

        local next = createCoinsGame(world, "job-b")
        expect.truthy(next.playerData.loadAsync(USER_ID).ok, "loaded elsewhere")
        expect.equal(next.balance(USER_ID), #seen, "every change of a hook was saved, the last one too")
        expect.equal(world.failures, {})
    end)

    spec.test("a teleport runs the hooks as the last save, and its destination finds their change", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local lasts: { boolean } = {}
        game.playerData.beforeSave(function(id, last)
            table.insert(lasts, last)
            game.playerData.apply(id, game.earn, 7)
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        local sent = false
        local result = game.playerData.teleportAsync(USER_ID, function()
            sent = true
        end)
        expect.truthy(result.ok and sent, "sent")
        expect.equal(lasts, { true })
        local destination = createCoinsGame(world, "job-b")
        expect.truthy(destination.playerData.loadAsync(USER_ID).ok, "loaded at the destination")
        expect.equal(destination.balance(USER_ID), 7)
    end)

    spec.test("the shutdown runs the hooks once, as the last save", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local lasts: { boolean } = {}
        game.playerData.beforeSave(function(_id, last)
            table.insert(lasts, last)
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        world.close("job-a")
        world.advance(5)
        expect.equal(lasts, { true })
        expect.equal(game.playerData.sessionOf(USER_ID), nil, "released")
    end)

    spec.test("a hook that raises is reported and stops neither the others nor the save", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local after = 0
        game.playerData.beforeSave(function()
            error("broken hook")
        end)
        local stop = game.playerData.beforeSave(function()
            after += 1
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(after, 1)
        expect.equal(#world.failures, 1)
        expect.truthy(string.find(world.failures[1], "a beforeSave hook of the instance raised", 1, true) ~= nil)
        stop()
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(after, 1, "a removed hook runs no more")
    end)

    spec.test("a slice's collector fires changed for the value it replaces", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local changes: { string } = {}
        game.coins.changed(function(id, new, old, operation, args)
            table.insert(changes, `{id} {old.balance}->{new.balance} {operation or "nil"} {args or "nil"}`)
        end)
        game.coins.beforeSave(function(_id, data)
            return { balance = data.balance + 10 }
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(changes, { `{USER_ID} 0->10 nil nil` })
        expect.equal(game.balance(USER_ID), 10)
    end)
end
