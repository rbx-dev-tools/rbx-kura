-- The default rollout of the Deploying a format change page, played on the memory world: build 2
-- saves the new format at once; a server still on build 1 then refuses that player with
-- `NewerData`, writes nothing, and sends them away with the message, to join a new server.
local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local atOnceGame = require("./atOnceGame")

local USER = 1234567890
local MESSAGES = { loadFailed = "Your data could not be loaded. Please rejoin.", sessionLost = "Moved." }

type Gold = { gold: number }

return function(spec: SpecTypes.Spec)
    spec.test("an old server refuses what the new build saved and sends the player away", function(expect)
        local world = Testing.createMemoryWorld()
        -- Build 1: the slice before the rename.
        local old = Kura.createStore({ services = world.server("old"), storeName = "mygame" })
        local gold = old.slice<<Gold>>({ key = "inventory", default = { gold = 0 } })
        Kura.bindPlayers(old, MESSAGES)
        local oldPlayers = world.players("old")
        oldPlayers.join(USER)
        gold.update(USER, function(data)
            return { gold = data.gold + 7 }
        end)
        oldPlayers.leave(USER)

        -- Build 2 loads the player, runs the step, and saves the new format at once.
        local new = atOnceGame(world.server("new"))
        Kura.bindPlayers(new.store, MESSAGES)
        local newPlayers = world.players("new")
        newPlayers.join(USER)
        expect.equal(new.store.read(USER, new.inventory), { coins = 7 })
        newPlayers.leave(USER)
        local name = new.store.nameOf(USER)
        local saved = world.stored(name.store, name.key)

        -- Back on a build 1 server: refused before anything is written, the player sent away.
        oldPlayers.join(USER)
        expect.equal(oldPlayers.kicks, { `{USER} {MESSAGES.loadFailed}` })
        expect.equal(world.stored(name.store, name.key), saved, "nothing was written")
        local loaded = old.loadAsync(USER)
        expect.equal(loaded, { ok = false, reason = "NewerData" }, "the answer the page shows")
        expect.equal(
            world.warnings[1],
            `LoadFailed mygame/u{USER}: the load is refused (NewerData): the record holds slice "inventory" at migration version 1, and this build declares 0 steps`,
            "the warning the page shows"
        )
        local record = asTable(saved)
        local meta = asTable(record and record.meta)
        expect.equal(record and record.data, { inventory = { coins = 7 } }, "the data the page shows")
        expect.equal(meta and meta.versions, { inventory = 1 }, "the version the page shows")
        expect.equal(world.failures, {})
    end)
end
