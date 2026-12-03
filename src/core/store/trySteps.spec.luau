-- Named steps on the memory of a session, as a module runs them through the host (design 11.1):
-- a trial that keeps nothing, and steps decided earlier that no plug-in may stop.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local hostOf = require("./hostOf")

type Session = KuraTypes.Session

local USER = 1234567890
local KEY = "u1234567890"

local function sessionOf(store: KuraTypes.Store): Session
    local session = hostOf(store).sessionOf(hostOf(store).recordOf(USER))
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
        game.store.signals.applied.connect(function(_: KuraTypes.Applied)
            events += 1
        end)
        game.store.loadAsync(USER)
        local host = hostOf(game.store)
        local session = sessionOf(game.store)
        game.store.apply(USER, game.earn, 10)
        local steps: { KuraTypes.NamedStep } = {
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
        game.store.loadAsync(USER)
        local host = hostOf(game.store)
        local session = sessionOf(game.store)
        local unknown = host.steps(session, { { operation = "Coins.gone", args = 1 } }, "decided", nil)
        expect.equal(unknown, { ok = false, reason = "UnknownOperation", detail = "Coins.gone", slices = {} })
        local raised = host.steps(session, {
            { operation = "Coins.earn", args = 5 },
            { operation = "Coins.earn", args = "not a number" },
        }, "decided", nil)
        expect.equal(raised.reason, "Raised")
        local failure = asTable(raised.detail)
        local traceback = if failure then failure.traceback else nil
        expect.truthy(
            type(traceback) == "string" and string.find(traceback, "runStep", 1, true),
            "with the stack of the error"
        )
        expect.equal(game.balance(USER), 0, "all or nothing")
        if game.store.loadAsync(USER).ok then
            game.store.releaseAsync(session)
        end
        expect.equal(host.steps(session, {}, "trial", nil).reason, "NotLoaded")
    end)

    spec.test(
        "decided steps are kept whatever a plug-in says of moves of value, not whatever the lease says",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local readOnly = false
            hostOf(game.store).register({
                name = "spec-switches",
                zones = {},
                moveBlocked = function(_: Session, _: string?): KuraTypes.BlockReason?
                    return if readOnly then "Closed" else nil
                end,
            })
            local owner: KuraTypes.Plugin = {
                name = "spec-owner",
                zones = {},
                changeBlocked = function(_: Session, slice: string): KuraTypes.BlockReason?
                    return if readOnly and slice == "coins" then "Busy" else nil
                end,
            }
            hostOf(game.store).register(owner)
            local counterparts: { string? } = {}
            game.store.signals.applied.connect(function(event: KuraTypes.Applied)
                table.insert(counterparts, event.counterpart)
            end)
            game.store.loadAsync(USER)
            local host = hostOf(game.store)
            local session = sessionOf(game.store)
            game.store.apply(USER, game.earn, 10)
            readOnly = true
            local spend: { KuraTypes.NamedStep } = { { operation = "Coins.spend", args = 4 } }
            expect.equal(host.steps(session, spend, "trial", nil).reason, "Busy", "a trial asks the plug-ins")
            expect.equal(host.steps(session, spend, "decided", "player/u2345678901", owner).ok, true)
            expect.equal(game.balance(USER), 6)
            expect.equal(counterparts, { "player/u2345678901" })

            -- The lease of the core is another matter: a save that fails closes it for everybody.
            readOnly = false
            world.failNext("UpdateAsync", KEY, "before")
            game.store.saveAsync(USER)
            readOnly = true
            expect.equal(host.steps(session, spend, "decided", nil, owner).reason, "NotConfirmed")
            expect.equal(game.balance(USER), 6)
        end
    )

    spec.test("decided steps are run for the plug-in that reserves their slices, and for nobody else", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local host = hostOf(game.store)
        local closed = true
        local switches: KuraTypes.Plugin = {
            name = "spec-switches",
            zones = {},
            moveBlocked = function(_: Session, _: string?): KuraTypes.BlockReason?
                return if closed then "Closed" else nil
            end,
        }
        local mine, theirs = false, false
        local owner: KuraTypes.Plugin = {
            name = "spec-owner",
            zones = {},
            changeBlocked = function(_: Session, slice: string): KuraTypes.BlockReason?
                return if mine and slice == "coins" then "Busy" else nil
            end,
        }
        local other: KuraTypes.Plugin = {
            name = "spec-other",
            zones = {},
            changeBlocked = function(_: Session, _: string): KuraTypes.BlockReason?
                return if theirs then "Closed" else nil
            end,
        }
        host.register(switches)
        host.register(owner)
        host.register(other)
        game.store.loadAsync(USER)
        local session = sessionOf(game.store)
        game.store.apply(USER, game.earn, 10)
        local spend: { KuraTypes.NamedStep } = { { operation = "Coins.spend", args = 4 } }
        local function decided(by: KuraTypes.Plugin?): KuraTypes.Tried
            return host.steps(session, spend, "decided", nil, by)
        end

        -- Game code that asks for decided steps moves nothing past the closed switch.
        local refused: KuraTypes.Tried = { ok = false, reason = "NotReserved", detail = "coins", slices = { "coins" } }
        expect.equal(decided(nil), refused, "nobody is named")
        expect.equal(decided(owner), refused, "the plug-in reserves nothing now")
        mine = true
        expect.equal(decided(nil), refused, "a reservation of somebody else is not one of the caller")
        expect.equal(decided(switches), refused, "a registered plug-in that does not reserve the slice")
        local stranger: KuraTypes.Plugin = {
            name = "spec-owner",
            zones = {},
            changeBlocked = function(_: Session, _: string): KuraTypes.BlockReason?
                return "Busy"
            end,
        }
        expect.equal(decided(stranger), refused, "a plug-in is the table it registered, not its name")
        expect.equal(game.balance(USER), 10)

        -- The reservation of another plug-in still stands against them.
        theirs = true
        expect.equal(decided(owner).reason, "Closed")
        theirs = false
        expect.equal(decided(owner).ok, true, "the plug-in's own reservation lets its steps through")
        expect.equal(game.balance(USER), 6)
        local earned = game.store.apply(USER, game.earn, 1)
        expect.equal(if earned.ok then "ok" else earned.reason, "Busy", "and nothing else")
    end)

    spec.test(
        "the game's allow hooks are asked about trial steps, as a debit, and never about decided ones",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local reserved = false
            local owner: KuraTypes.Plugin = {
                name = "spec-owner",
                zones = {},
                changeBlocked = function(_: Session, _: string): KuraTypes.BlockReason?
                    return if reserved then "Busy" else nil
                end,
            }
            local host = hostOf(game.store)
            host.register(owner)
            local origins: { KuraTypes.Origin } = {}
            local refuses = false
            game.store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
                table.insert(origins, request.origin)
                return if refuses then "Limited" else nil
            end)
            game.store.loadAsync(USER)
            local session = sessionOf(game.store)
            game.store.apply(USER, game.earn, 10)
            local spend: { KuraTypes.NamedStep } = { { operation = "Coins.spend", args = 4 } }

            refuses = true
            local tried = host.steps(session, spend, "trial", nil)
            expect.equal(tried.reason, "Limited", "a hook refuses the trial, so the transaction is never prepared")
            expect.equal(origins, { "game", "debit" })

            -- What a prepare accepted and a write made durable is completed whatever the hook says now.
            reserved = true
            expect.equal(host.steps(session, spend, "decided", nil, owner).ok, true)
            expect.equal(#origins, 2, "no hook was asked")
            expect.equal(game.balance(USER), 6)
        end
    )
end
