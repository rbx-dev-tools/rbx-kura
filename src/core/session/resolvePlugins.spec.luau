-- The load, as the plug-ins resolve it (design 11.1), on simulated services.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createNotesPlugin = require("../../testing/createNotesPlugin")
local readRecord = require("../record/readRecord")

type Session = PlayerDataTypes.Session

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

return function(spec: SpecTypes.Spec)
    spec.test("a load is resolved by the plug-ins with the zones the record held", function(expect)
        local world = createMemoryWorld()
        local first = createCoinsGame(world, "a")
        createNotesPlugin(first.playerData)
        local loaded = first.playerData.loadAsync(USER)
        local held = first.playerData.host.sessionOf("player/u1234567890")
        if not loaded.ok or held == nil then
            error("the first load failed")
        end
        first.playerData.host.setZone(held, "notes", { kept = 7 })
        expect.equal(first.playerData.releaseAsync(loaded.value), "Saved")

        local second = createCoinsGame(world, "b")
        local host = second.playerData.host
        local seenAtLoad: unknown = nil
        local heldAtLoad, readable = false, true
        createNotesPlugin(second.playerData, function(session: Session, seen: { [string]: unknown }): boolean
            seenAtLoad = seen.notes
            heldAtLoad = host.isHeld(session)
            readable = second.playerData.read(USER, second.coins) ~= nil
            -- A module may credit a record while it loads.
            return host.apply(session, "Coins.earn", 5, "player/u2345678901", "credit").ok
        end)
        expect.truthy(second.playerData.loadAsync(USER).ok)
        expect.equal(seenAtLoad, { kept = 7 })
        expect.equal(heldAtLoad, true, "the handle works from resolveOnLoad on")
        expect.equal(readable, false, "the game reads nothing before `loaded`")
        expect.equal(second.balance(USER), 5)
        local session = host.sessionOf("player/u1234567890")
        expect.equal(if session ~= nil then host.zone(session, "notes") else nil, { kept = 7 })
    end)

    spec.test("a plug-in that refuses a load gets the record released, and hears of the end", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local plugin = createNotesPlugin(game.playerData, function(_: Session, _: { [string]: unknown }): boolean
            return false
        end)
        local result = game.playerData.loadAsync(USER)
        expect.equal(result, { ok = false, reason = "Unresolved" })
        expect.equal(game.balance(USER), nil)
        expect.equal(#plugin.ended, 1)
        local record = readRecord(world.stored(STORE, KEY))
        expect.equal(record and record.meta.owner.sessionId, nil, "nobody holds the record")
        expect.truthy(record ~= nil and record.meta.owner.epoch == 1, "and the epoch stays")
    end)

    spec.test("a plug-in that throws fails the load and is reported", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        createNotesPlugin(game.playerData, function(_: Session, _: { [string]: unknown }): boolean
            error("the module is broken")
        end)
        expect.equal(game.playerData.loadAsync(USER).ok, false)
        expect.equal(#world.failures, 1)
        expect.truthy(string.find(world.failures[1], "the module is broken", 1, true) ~= nil)
    end)
end
