-- Values in memory through a whole instance (requirements A5, A10; design 19, 20.5): the freeze
-- by default everywhere and its override per slice in production, the writing modes and their
-- override per operation, the Studio warning of a slow copy, and a write that changes nothing.
local ControlTypes = require("../control/ControlTypes")
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local startInstance = require("../../../bench/spec/startInstance")

type Item = { id: string, count: number }
type Bag = { items: { Item } }

local USER = 1234567890

local function bag(): Bag
    return { items = { { id = "a", count = 1 }, { id = "b", count = 2 }, { id = "c", count = 3 } } }
end

local function start(
    environment: ControlTypes.Environment
): (KuraTypes.Store, TestingTypes.MemoryWorld, { now: number })
    local started = startInstance(environment, nil)
    return started.store, started.world, started.time
end

return function(spec: SpecTypes.Spec)
    spec.test("a read value changed in place raises on a live server by default", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag() })
        store.loadAsync(USER)
        local held = store.read(USER, slice)
        expect.truthy(held ~= nil)
        if held ~= nil then
            local changed = pcall(function()
                held.items[1].count = 99
            end)
            expect.equal(changed, false, "a nested table is frozen too")
        end
    end)

    spec.test("a slice may turn the freeze off on a live server, never in Studio or tests", function(expect)
        local environments: { ControlTypes.Environment } = { "live", "studio", "test" }
        for _, environment in environments do
            local where: ControlTypes.Environment = if environment == "live"
                then "live"
                elseif environment == "studio" then "studio"
                else "test"
            local store = start(where)
            local loose = store.slice({ key = "loose", default = bag(), freezeValues = false })
            local kept = store.slice({ key = "kept", default = bag() })
            store.loadAsync(USER)
            local changed = pcall(function()
                local value = store.read(USER, loose)
                if value ~= nil then
                    value.items[1].count = 99
                end
            end)
            expect.equal(changed, environment == "live", `{environment}: the slice that turned it off`)
            local other = pcall(function()
                local value = store.read(USER, kept)
                if value ~= nil then
                    value.items[1].count = 99
                end
            end)
            expect.equal(other, false, `{environment}: the slice that did not`)
        end
    end)

    spec.test("in copy mode an operation changes its copy in place, and sharing is kept", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag() })
        local drop = slice.operation({
            name = "Bag.dropFirst",
            run = function(data: Bag, _: nil): (Bag?, nil)
                table.remove(data.items, 1)
                return data, nil
            end,
        })
        store.loadAsync(USER)
        local before = store.read(USER, slice)
        expect.truthy(store.apply(USER, drop, nil).ok)
        local after = store.read(USER, slice)
        expect.truthy(before ~= nil and after ~= nil)
        if before ~= nil and after ~= nil then
            expect.equal(#after.items, 2)
            expect.equal(rawequal(after.items[1], before.items[2]), true, "the shifted item is the old table")
            expect.equal(rawequal(after.items[2], before.items[3]), true, "the shifted item is the old table")
            expect.equal(table.isfrozen(after.items), true, "what is new is frozen")
        end
    end)

    spec.test("in clone mode a forgotten clone raises and changes nothing", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag(), writes = "clone" })
        local forgot = slice.operation({
            name = "Bag.forgot",
            run = function(data: Bag, _: nil): (Bag?, nil)
                data.items[1].count += 1
                return data, nil
            end,
        })
        local cloned = slice.operation({
            name = "Bag.cloned",
            run = function(data: Bag, _: nil): (Bag?, nil)
                local items = table.clone(data.items)
                items[1] = { id = items[1].id, count = items[1].count + 1 }
                return { items = items }, nil
            end,
        })
        store.loadAsync(USER)
        local before = store.read(USER, slice)
        local refused = store.apply(USER, forgot, nil)
        expect.equal(refused.ok, false)
        expect.equal(if not refused.ok then refused.reason else nil, "Raised")
        expect.equal(rawequal(store.read(USER, slice), before), true, "nothing changed")
        expect.truthy(store.apply(USER, cloned, nil).ok)
        local after = store.read(USER, slice)
        if before ~= nil and after ~= nil then
            expect.equal(after.items[1].count, 2)
            expect.equal(rawequal(after.items[2], before.items[2]), true, "an untouched item is shared")
        end
    end)

    spec.test("an operation's writing mode overrides its slice's", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag(), writes = "clone" })
        local inPlace = slice.operation({
            name = "Bag.inPlace",
            writes = "copy",
            run = function(data: Bag, _: nil): (Bag?, nil)
                data.items[1].count += 1
                return data, nil
            end,
        })
        store.loadAsync(USER)
        expect.truthy(store.apply(USER, inPlace, nil).ok)
        local after = store.read(USER, slice)
        expect.equal(if after ~= nil then after.items[1].count else nil, 2)
    end)

    spec.test("in Studio a copy over the threshold warns once per slice, naming clone mode", function(expect)
        local environments: { ControlTypes.Environment } = { "studio", "live" }
        for _, environment in environments do
            local where: ControlTypes.Environment = if environment == "studio" then "studio" else "live"
            local store, world, time = start(where)
            local slice = store.slice({ key = "bag", default = bag() })
            local slow = slice.operation({
                name = "Bag.slow",
                run = function(data: Bag, _: nil): (Bag?, nil)
                    time.now += 0.002
                    data.items[1].count += 1
                    return data, nil
                end,
            })
            local quick = slice.operation({
                name = "Bag.quick",
                run = function(data: Bag, _: nil): (Bag?, nil)
                    time.now += 0.0002
                    data.items[2].count += 1
                    return data, nil
                end,
            })
            store.loadAsync(USER)
            store.apply(USER, quick, nil)
            local quiet = #world.warnings
            store.apply(USER, slow, nil)
            store.apply(USER, slow, nil)
            local warned: { string } = {}
            for index = quiet + 1, #world.warnings do
                table.insert(warned, world.warnings[index])
            end
            if environment == "studio" then
                expect.equal(#warned, 1, "once per slice")
                local text = warned[1] or ""
                expect.truthy(string.find(text, 'slice "bag"', 1, true) ~= nil, text)
                expect.truthy(string.find(text, 'writes = "clone"', 1, true) ~= nil, text)
            else
                expect.equal(#warned, 0, "never on a live server")
            end
        end
    end)

    spec.test("an update or an operation that returns its argument fires nothing", function(expect)
        local store, world = start("test")
        local slice = store.slice({ key = "bag", default = bag(), writes = "clone" })
        local same = slice.operation({
            name = "Bag.same",
            run = function(data: Bag, _: nil): (Bag?, string)
                return data, "nothing to do"
            end,
        })
        local heard = 0
        slice.changed(function()
            heard += 1
        end)
        store.loadAsync(USER)
        local before = store.read(USER, slice)
        local updated = slice.update(USER, function(data: Bag): Bag?
            return data
        end)
        expect.truthy(updated.ok)
        local applied = store.apply(USER, same, nil)
        expect.equal(if applied.ok then applied.value else nil, "nothing to do", "the result still comes back")
        expect.equal(heard, 0, "no changed")
        expect.equal(rawequal(store.read(USER, slice), before), true, "the value is the same table")
        expect.equal(#world.failures, 0)
    end)

    spec.test("in copy mode a write equal to the old value is the old value and fires nothing", function(expect)
        local store = start("test")
        local slice = store.slice({ key = "bag", default = bag() })
        local heard = 0
        slice.changed(function()
            heard += 1
        end)
        store.loadAsync(USER)
        local before = store.read(USER, slice)
        local updated = slice.update(USER, function(data: Bag): Bag?
            data.items[1].count += 1
            data.items[1].count -= 1
            return data
        end)
        expect.truthy(updated.ok)
        expect.equal(heard, 0)
        expect.equal(rawequal(store.read(USER, slice), before), true)
    end)

    spec.test("an update refused by the inferred validator names the part that differs", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag() })
        store.loadAsync(USER)
        local result = slice.update(USER, function(data: Bag): Bag?
            local items = table.clone(data.items)
            items[2] = ({ id = "b", count = "two" } :: unknown) :: Item -- a wrong item, on purpose
            return { items = items }
        end)
        expect.equal(if result.ok then nil else result.reason, "Invalid")
        local detail = if result.ok then "" else tostring(result.detail)
        expect.truthy(string.find(detail, "items[2].count: a number expected, got a string", 1, true) ~= nil, detail)
    end)

    spec.test("in copy mode an edit that makes a cycle is refused, not walked for ever", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag() })
        store.loadAsync(USER)
        local result = slice.update(USER, function(data: Bag): Bag?
            local looped = (data :: unknown) :: { [string]: unknown } -- a Bag with a field more, on purpose
            looped.self = data
            return data
        end)
        expect.equal(if result.ok then nil else result.reason, "Invalid")
        expect.equal(store.read(USER, slice), bag())
    end)

    spec.test("in clone mode a live slice with its freeze off still gets a frozen value", function(expect)
        local store = start("live")
        local slice = store.slice({ key = "bag", default = bag(), freezeValues = false, writes = "clone" })
        store.loadAsync(USER)
        local result = slice.update(USER, function(data: Bag): Bag?
            -- A forgotten clone: changed in place, and the same table returned.
            data.items[1].count = 99
            return data
        end)
        expect.equal(if result.ok then nil else result.reason, "Raised", "the change in place raises")
        local held = store.read(USER, slice)
        expect.equal(held and held.items[1].count, 1, "nothing changed unseen")
    end)

    spec.test("in Studio a record kept over a few writes a second warns once; spread out, never", function(expect)
        for _, case in
            {
                { environment = "studio", gap = 0, warned = 1 },
                { environment = "studio", gap = 0.2, warned = 0 },
                { environment = "live", gap = 0, warned = 0 },
            }
        do
            local environment: ControlTypes.Environment = if case.environment == "live" then "live" else "studio"
            local store, world, time = start(environment)
            local slice = store.slice({ key = "bag", default = bag() })
            store.loadAsync(USER)
            for count = 1, 30 do
                time.now += case.gap
                slice.update(USER, function(data: Bag): Bag?
                    local items = table.clone(data.items)
                    items[1] = { id = "a", count = count + 1 }
                    return { items = items }
                end)
            end
            local warned = 0
            for _, warning in world.warnings do
                if string.find(warning, "writes within", 1, true) ~= nil then
                    warned += 1
                end
            end
            expect.equal(warned, case.warned, `{case.environment}, {case.gap} s apart`)
        end
    end)
end
