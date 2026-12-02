-- The value a slice's `beforeSave` collector hands over goes through exactly the checks of
-- `slice.update` (requirements A3, A14, A27, E7): the `allow` hooks, the valuables, the shape and
-- the size. A refused value keeps the slice as it was, the save goes on, and the refusal is told
-- through a warning, the signal `beforeSaveRefused` and an event of the log.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local startInstance = require("../../../bench/spec/startInstance")

local USER = 1234567890

type Coins = { balance: number }
type Refusal = { slice: string, reason: KuraTypes.Reason }

local function balanceOf(data: Coins): number
    return data.balance
end

-- A store as a live server or the test world runs it, a `coins` slice whose collector hands over
-- `next.value`, and the refusals its signal tells.
local function build(environment: "live" | "test", options: { [string]: unknown }?)
    local started = startInstance(environment, options)
    local store = started.store
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 50 },
        valuables = { coins = balanceOf },
        maxBytes = 200,
    })
    local nextValue: { value: Coins? } = { value = nil }
    coins.beforeSave(function(_id, _data): Coins?
        return nextValue.value
    end)
    local refusals: { Refusal } = {}
    store.signals.beforeSaveRefused.connect(function(_id, slice, reason)
        table.insert(refusals, { slice = slice, reason = reason })
    end)
    assert(store.loadAsync(USER).ok, "loaded")
    return started, store, coins, nextValue, refusals
end

local function logged(logs: { ServiceTypes.LogEvent }, outcome: string): boolean
    for _, event in logs do
        if event.step == "collect" and event.level == "warn" and event.outcome == outcome then
            return true
        end
    end
    return false
end

return function(spec: SpecTypes.Spec)
    spec.test("an allow hook refuses a collected value as it refuses an update", function(expect)
        local started, store, coins, nextValue, refusals = build("test", nil)
        local asked: { KuraTypes.Request } = {}
        coins.allow(function(request)
            table.insert(asked, request)
            return "Closed"
        end)
        nextValue.value = { balance = 70 }
        expect.equal(store.saveAsync(USER), "Saved", "the save goes on")
        expect.equal(store.read(USER, coins), { balance = 50 }, "the slice kept its value")
        expect.equal(#asked, 1)
        expect.equal(asked[1].operation, nil, "asked about an update")
        expect.equal(asked[1].slice, "coins")
        expect.equal(refusals, { { slice = "coins", reason = "Closed" } })
        started.world.advance(1)
        expect.truthy(logged(started.world.logs, "Closed"), "an event of the log, debug off")
    end)

    spec.test("a collected value that lowers an amount is refused under strictUpdates", function(expect)
        local _started, store, coins, nextValue, refusals = build("test", nil)
        nextValue.value = { balance = 10 }
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(store.read(USER, coins), { balance = 50 })
        expect.equal(refusals, { { slice = "coins", reason = "Invalid" } })
        nextValue.value = { balance = 90 }
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(store.read(USER, coins), { balance = 90 }, "a gain is kept")
    end)

    spec.test("on a live server a lowering collected value is kept, counted and warned of", function(expect)
        local started, store, coins, nextValue, refusals = build("live", nil)
        nextValue.value = { balance = 10 }
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(store.read(USER, coins), { balance = 10 }, "applied in production")
        expect.equal(started.world.counts["update.loweredTotal"], 1)
        expect.equal(refusals, {})
        local warned = false
        for _, warning in started.world.warnings do
            warned = warned or string.find(warning, 'slice "coins" lowered the valuable "coins"', 1, true) ~= nil
        end
        expect.truthy(warned, "reported as an update is")
    end)

    spec.test("a collected value of the wrong shape or too large is refused", function(expect)
        local started, store, coins, nextValue, refusals = build("test", nil)
        local wrong = ({ balance = "many" } :: unknown) :: Coins -- a value of the wrong shape on purpose
        nextValue.value = wrong
        expect.equal(store.saveAsync(USER), "Saved")
        local large = ({ balance = 60, note = string.rep("x", 400) } :: unknown) :: Coins -- too large on purpose, with a field Coins lacks
        nextValue.value = large
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(store.read(USER, coins), { balance = 50 })
        expect.equal(refusals, { { slice = "coins", reason = "Invalid" }, { slice = "coins", reason = "TooLarge" } })
        expect.equal(started.world.counts["collect.refused"], 2)
    end)
end
