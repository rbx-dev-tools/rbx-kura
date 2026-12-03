-- What a module reaches through the host of an instance (design 11.1), on simulated services.
-- The zones in the saves are in `session/mergeZones.spec`, the load in `resolvePlugins.spec`.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createNotesPlugin = require("../../testing/createNotesPlugin")
local hostOf = require("./hostOf")

type Session = KuraTypes.Session
type SaveContext = KuraTypes.SaveContext

local USER = 1234567890

local function sessionOf(store: KuraTypes.Store): Session
    local session = hostOf(store).sessionOf(hostOf(store).recordOf(USER))
    if session == nil then
        error("no session is held")
    end
    return session
end

return function(spec: SpecTypes.Spec)
    spec.test("an operation applied by name says what it moved, and tells the listeners", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local events: { KuraTypes.Applied } = {}
        game.store.signals.applied.connect(function(event: KuraTypes.Applied)
            table.insert(events, event)
        end)
        game.store.loadAsync(USER)
        local host = hostOf(game.store)
        local session = sessionOf(game.store)
        local earned = host.apply(session, "Coins.earn", 40, "player/u2345678901", "credit")
        expect.equal(earned.ok, true)
        expect.equal(earned.value, 40)
        expect.equal(earned.deltas, { coins = 40 })
        expect.equal(earned.balances, { coins = 40 })
        local spent = host.apply(session, "Coins.spend", 15, nil, "debit")
        expect.equal(spent.deltas, { coins = -15 })
        expect.equal(spent.balances, { coins = 25 })
        expect.equal(events[1].counterpart, "player/u2345678901")
        expect.equal(events[1].record, "player/u1234567890")
        expect.equal(events[1].session, "a#1")
        expect.equal(events[2].balances, { coins = 25 })
        expect.equal(events[2].counterpart, nil)

        local refused = host.apply(session, "Coins.spend", 500, nil, "debit")
        expect.equal(refused.ok, false)
        expect.equal(refused.reason, "Refused")
        expect.equal(refused.detail, 25)
        expect.equal(host.apply(session, "Coins.unknown", 1, nil, "debit").reason, "UnknownOperation")
        expect.equal(host.apply(session, "Coins.earn", "not a number", nil, "debit").reason, "Raised")
        expect.equal(game.balance(USER), 25)
        expect.equal(#events, 2, "a refused operation tells nobody")
    end)

    spec.test("a plug-in blocks moves of value, and the host asks the hooks of the game", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local readOnly, open = false, true
        hostOf(game.store).register({
            name = "spec-block",
            zones = {},
            moveBlocked = function(_: Session, _: string?): KuraTypes.BlockReason?
                return if readOnly then "Closed" else nil
            end,
        })
        game.store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
            return if request.args == nil and not open then "Closed" else nil
        end)
        game.store.loadAsync(USER)
        local host = hostOf(game.store)
        local session = sessionOf(game.store)
        game.store.apply(USER, game.earn, 10)
        readOnly = true
        expect.equal(game.store.canMoveValue(USER), false)
        expect.equal(host.canMoveValue(session), false)
        expect.equal(game.store.apply(USER, game.spend, 5), { ok = false, reason = "Closed" })
        expect.truthy(game.store.apply(USER, game.earn, 1).ok, "nothing but moves of value is blocked")
        expect.equal(game.store.saveAsync(USER), "Saved", "saves continue")
        readOnly = false
        expect.truthy(game.store.apply(USER, game.spend, 5).ok)
        expect.equal(host.allow(session, "Coins.spend", "player/u2345678901"), nil)
        open = false
        expect.equal(host.allow(session, "Coins.spend", "player/u2345678901"), "Closed")
        expect.equal(host.allow(session, "Coins.unknown", "player/u2345678901"), nil)
    end)

    spec.test(
        "a plug-in that throws when asked blocks moves of value, and its error is reported with its stack",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local function broken(): KuraTypes.BlockReason?
                error("boom", 0)
            end
            hostOf(game.store).register({
                name = "spec-broken",
                zones = {},
                moveBlocked = function(_: Session, _: string?): KuraTypes.BlockReason?
                    return broken()
                end,
            })
            game.store.loadAsync(USER)
            expect.equal(game.store.canMoveValue(USER), false, "the doubt goes to the safe side")
            local failure = world.failures[1] or ""
            expect.equal(string.find(failure, 'moveBlocked of the plug-in "spec-broken" raised: boom\n', 1, true), 1)
            expect.truthy(string.find(failure, "function broken", 1, true), "the function that raised is in the stack")
        end
    )

    spec.test("the handle of a session that ended reaches nothing, whoever holds the record now", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local plugin = createNotesPlugin(game.store)
        local loaded = game.store.loadAsync(USER)
        local host = hostOf(game.store)
        local old = sessionOf(game.store)
        host.setZone(old, "notes", { mine = true })
        if loaded.ok then
            game.store.releaseAsync(loaded.value)
        end
        expect.equal(plugin.ended, { old.sessionId })
        expect.equal(plugin.saves[#plugin.saves].outcome, "Saved")
        game.store.loadAsync(USER)
        local new = sessionOf(game.store)
        expect.truthy(new ~= old and new.sessionId ~= old.sessionId)
        expect.equal(host.isHeld(old), false)
        expect.equal(host.zone(old, "notes"), nil)
        host.setZone(old, "notes", { late = true })
        expect.equal(host.zone(new, "notes"), { mine = true }, "the late call changed nothing")
        expect.equal(host.apply(old, "Coins.earn", 5, nil, "debit").reason, "NotLoaded")
        expect.equal(host.saveAsync(old), "NotOwned")
        expect.equal(host.canMoveValue(old), false)
    end)

    spec.test("a record is named the same on every server, and placed by its name", function(expect)
        local world = createMemoryWorld()
        local host = hostOf(createCoinsGame(world, "a").store)
        expect.equal(host.recordOf(USER), "player/u1234567890")
        expect.equal(host.recordOf("plot-17"), "world/wplot-17")
        expect.equal(host.locate("player/u1234567890"), { store = "spec", key = "u1234567890" })
        expect.equal(host.locate("world/wplot-17"), { store = "spec.world", key = "wplot-17" })
        expect.equal(host.locate("player/wplot-17"), nil, "a key of another kind")
        expect.equal(host.locate("guild/g1"), nil)
        expect.equal(host.locate("nothing"), nil)
        expect.equal(host.storeName("decisions"), "spec.decisions", "a store of a module")
        expect.equal(
            string.find(tostring(select(2, pcall(host.storeName, "a.b", nil))), "may only hold", 1, true) ~= nil,
            true
        )
        expect.equal(host.sessionOf("player/u1234567890"), nil, "nothing is loaded")
    end)

    spec.test("a host names its instance and says which operations it declares", function(expect)
        -- What a module over several instances routes a step with (design 36.3, 36.4).
        local world = createMemoryWorld()
        local host = hostOf(createCoinsGame(world, "a").store)
        expect.equal(host.instanceName, "spec", "the store name the game gave, as is")
        expect.equal(host.declares("Coins.earn"), true)
        expect.equal(host.declares("Coins.unknown"), false)
    end)

    spec.test("a plug-in registers once, before any load, on zones that are free", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local host = hostOf(game.store)
        local function merge(_: string, stored: unknown, _: unknown, _: SaveContext): unknown
            return stored
        end
        host.register({ name = "one", zones = { "notes" }, merge = merge })
        expect.fails(function()
            host.register({ name = "one", zones = {} })
        end, "the same name")
        expect.fails(function()
            host.register({ name = "two", zones = { "notes" }, merge = merge })
        end, "a zone of another plug-in")
        expect.fails(function()
            host.register({ name = "three", zones = { "owner" }, merge = merge })
        end, "a field of the core")
        expect.fails(function()
            host.register({ name = "four", zones = { "free" } })
        end, "a zone with no merge")
        game.store.loadAsync(USER)
        expect.fails(function()
            host.register({ name = "five", zones = {} })
        end, "after a load")
    end)

    spec.test("a shutdown tells the plug-ins before it releases anything", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local order: { string } = {}
        hostOf(game.store).register({
            name = "spec-close",
            zones = {},
            beforeClose = function()
                table.insert(order, if hostOf(game.store).closing() then "closing" else "open")
                table.insert(order, if game.balance(USER) ~= nil then "held" else "released")
            end,
        })
        hostOf(game.store).ended(function(_: Session)
            table.insert(order, "ended")
        end)
        game.store.loadAsync(USER)
        world.close("a")
        expect.equal(order, { "closing", "held", "ended" })
        expect.equal(world.failures, {})
    end)
end
