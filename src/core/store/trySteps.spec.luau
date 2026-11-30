-- Named steps on the memory of a session, as a module runs them through the host (design 11.1):
-- a trial that keeps nothing, and steps decided earlier that no plug-in may stop.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Session = PlayerDataTypes.Session

local USER = 1234567890
local KEY = "u1234567890"

local function sessionOf(playerData: PlayerDataTypes.PlayerData): Session
    local session = playerData.host.sessionOf(playerData.host.recordOf(USER))
    if session == nil then
        error("no session is held")
    end
    return session
end

return function(spec: SpecTypes.Spec)
    spec.test("a trial says whether the steps are accepted and keeps nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local events = 0
        game.playerData.signals.applied.connect(function(_: PlayerDataTypes.Applied)
            events += 1
        end)
        game.playerData.loadAsync(USER)
        local host = game.playerData.host
        local session = sessionOf(game.playerData)
        game.playerData.apply(USER, game.earn, 10)
        local steps: { PlayerDataTypes.NamedStep } = {
            { operation = "Coins.spend", args = 4 },
            { operation = "Coins.spend", args = 6 },
        }
        expect.equal(host.steps(session, steps, "trial", nil), { ok = true, slices = { "coins" } })
        expect.equal(game.balance(USER), 10, "memory is as it was")
        expect.equal(events, 1, "nobody is told of a trial")

        table.insert(steps, { operation = "Coins.spend", args = 1 })
        local refused = host.steps(session, steps, "trial", nil)
        expect.equal(refused.ok, false)
        expect.equal(refused.reason, "Refused", "each step runs on what the steps before it made")
        expect.equal(refused.detail, 0)
        expect.equal(refused.slices, { "coins" })
    end)

    spec.test("steps never raise: an unknown name and an operation that throws are answers", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.playerData.loadAsync(USER)
        local host = game.playerData.host
        local session = sessionOf(game.playerData)
        local unknown = host.steps(session, { { operation = "Coins.gone", args = 1 } }, "decided", nil)
        expect.equal(unknown, { ok = false, reason = "UnknownOperation", detail = "Coins.gone", slices = {} })
        local raised = host.steps(session, {
            { operation = "Coins.earn", args = 5 },
            { operation = "Coins.earn", args = "not a number" },
        }, "decided", nil)
        expect.equal(raised.reason, "Raised")
        expect.equal(game.balance(USER), 0, "all or nothing")
        if game.playerData.loadAsync(USER).ok then
            game.playerData.releaseAsync(session)
        end
        expect.equal(host.steps(session, {}, "trial", nil).reason, "NotLoaded")
    end)

    spec.test(
        "decided steps are kept whatever a plug-in says of the exits, not whatever the lease says",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local readOnly = false
            game.playerData.host.register({
                name = "spec-switches",
                zones = {},
                exitBlocked = function(_: Session, _: string?): string?
                    return if readOnly then "Closed" else nil
                end,
            })
            local counterparts: { string? } = {}
            game.playerData.signals.applied.connect(function(event: PlayerDataTypes.Applied)
                table.insert(counterparts, event.counterpart)
            end)
            game.playerData.loadAsync(USER)
            local host = game.playerData.host
            local session = sessionOf(game.playerData)
            game.playerData.apply(USER, game.earn, 10)
            readOnly = true
            local spend: { PlayerDataTypes.NamedStep } = { { operation = "Coins.spend", args = 4 } }
            expect.equal(host.steps(session, spend, "trial", nil).reason, "Closed", "a trial asks the plug-ins")
            expect.equal(host.steps(session, spend, "decided", "player/u2345678901").ok, true)
            expect.equal(game.balance(USER), 6)
            expect.equal(counterparts, { "player/u2345678901" })

            -- The lease of the core is another matter: a save that fails closes it for everybody.
            readOnly = false
            world.failNext("UpdateAsync", KEY, "before")
            game.playerData.saveAsync(USER)
            expect.equal(host.steps(session, spend, "decided", nil).reason, "Frozen")
            expect.equal(game.balance(USER), 6)
        end
    )
end
