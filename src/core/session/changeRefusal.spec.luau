-- A slice a plug-in reserves (design 11.1, 11.4): nothing changes it, whether or not value
-- leaves, and the rest of the record keeps working.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Session = PlayerDataTypes.Session
type Coins = createCoinsGame.Coins

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a reserved slice refuses an update, an operation and a collector, value or not", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local playerData = game.playerData
        local reserved: string? = nil
        local asked: { string } = {}
        playerData.host.register({
            name = "spec-reservation",
            zones = {},
            changeBlocked = function(_: Session, slice: string): PlayerDataTypes.Reason?
                table.insert(asked, slice)
                return if slice == reserved then "Busy" else nil
            end,
        })
        local notes = playerData.slice({ key = "notes", default = { text = "" } })
        local collected = 0
        playerData.beforeSave(game.coins, function(_: PlayerDataTypes.Id, data: Coins): Coins?
            collected += 1
            return { balance = data.balance + 1 }
        end)
        playerData.loadAsync(USER)
        playerData.apply(USER, game.earn, 10)
        expect.equal(asked, { "coins" })

        reserved = "coins"
        local edits = 0
        local update = playerData.update(USER, game.coins, function(data: Coins): Coins?
            edits += 1
            return { balance = data.balance + 5 }
        end)
        expect.equal(update, { ok = false, reason = "Busy" })
        expect.equal(edits, 0, "the edit is not even called")
        expect.equal(
            playerData.apply(USER, game.earn, 1),
            { ok = false, reason = "Busy" },
            "a credit moves no value out"
        )
        expect.equal(playerData.apply(USER, game.spend, 1), { ok = false, reason = "Busy" })
        local session = playerData.host.sessionOf(playerData.host.recordOf(USER))
        assert(session ~= nil, "no session")
        expect.equal(
            playerData.host.apply(session, "Coins.earn", 1, nil, "game").reason,
            "Busy",
            "a module is refused too"
        )
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(collected, 0, "a collector of the slice is not called while it is reserved")
        expect.equal(world.counts["collect.reserved"], 1)
        expect.equal(game.balance(USER), 10)
        local other = playerData.update(USER, notes, function(_: { text: string }): { text: string }?
            return { text = "hello" }
        end)
        expect.equal(other.ok, true, "the other slices keep working")

        reserved = nil
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(collected, 1, "what the collector held goes out with the next save")
        expect.equal(game.balance(USER), 11)
    end)

    spec.test(
        "a plug-in that throws when asked refuses the change, and the core says which hooks it calls",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local host = game.playerData.host
            host.register({
                name = "spec-broken",
                zones = {},
                changeBlocked = function(_: Session, _: string): PlayerDataTypes.Reason?
                    error("boom", 0)
                end,
            })
            game.playerData.loadAsync(USER)
            -- A reason of its own: "Frozen" passes by itself, a broken plug-in does not.
            expect.equal(game.playerData.apply(USER, game.earn, 1), { ok = false, reason = "PluginFailed" })
            expect.equal(world.counts["plugin.changeBlockedFailed"], 1, "counted")
            expect.equal(#world.failures, 1)
            local reported =
                string.find(world.failures[1], 'changeBlocked of the plug-in "spec-broken" raised: boom', 1, true)
            expect.equal(reported, 1, "the error goes to the report, with its stack")
            expect.truthy(string.find(world.failures[1], "reservationOf", 1, true), "the stack")
            expect.equal(host.supports("changeBlocked"), true)
            expect.equal(host.supports("exitBlocked"), true)
            expect.equal(host.supports("somethingLater"), false)
        end
    )
end
