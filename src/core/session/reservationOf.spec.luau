-- A reservation stored under the old name of a slice a move renamed (requirement S6, design 11.4,
-- 30.13): a transaction an older build prepared names the old key, and its steps must still apply
-- on the slice that now holds the data, while nothing else changes it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

type Session = PlayerDataTypes.Session
type Coins = { balance: number }

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a slice renamed by a move is reserved under its old name too", function(expect)
        local world = createMemoryWorld()
        local playerData = createPlayerData({ services = world.server("a"), game = "spec", dataVersion = 1 })
        local reserved = true
        local asked: { string } = {}
        local owner: PlayerDataTypes.Plugin = {
            name = "spec-transactions",
            zones = {},
            changeBlocked = function(_: Session, slice: string): PlayerDataTypes.Reason?
                table.insert(asked, slice)
                return if reserved and slice == "purse" then "Busy" else nil
            end,
        }
        playerData.host.register(owner)
        playerData.retiredSlice({ key = "purse" })
        local empty: Coins = { balance = 0 }
        local coins = playerData.slice({
            key = "coins",
            default = empty,
            migrations = {
                {
                    reads = { purse = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        return sources.purse
                    end,
                },
            },
        })
        coins.operation({
            name = "Coins.earn",
            run = function(data: Coins, amount: number): (Coins?, number)
                return { balance = data.balance + amount }, amount
            end,
        })
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.equal(asked, {}, "nothing asked yet")
        local update = coins.update(USER, function(data: Coins): Coins?
            return { balance = data.balance + 1 }
        end)
        expect.equal(update, { ok = false, reason = "Busy" }, "the reservation of the old name holds")
        expect.equal(asked, { "coins", "purse" })
        local session = playerData.host.sessionOf(playerData.host.recordOf(USER))
        assert(session ~= nil, "no session")
        local steps: { PlayerDataTypes.NamedStep } = { { operation = "Coins.earn", args = 5 } }
        expect.equal(playerData.host.steps(session, steps, "decided", nil, owner).ok, true, "its own steps apply")
        expect.equal(playerData.read(USER, coins), { balance = 5 })
        reserved = false
        expect.equal(
            coins.update(USER, function(data: Coins): Coins?
                return { balance = data.balance + 1 }
            end).ok,
            true,
            "and nothing else once it ends"
        )
    end)
end
