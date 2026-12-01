-- Values in memory through a whole instance (requirements A5, A10; design 19, 20.5): the freeze
-- by default everywhere and its override per slice in production, the writing modes and their
-- override per operation, the Studio warning of a slow copy, and a write that changes nothing.
local ControlTypes = require("../control/ControlTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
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
): (PlayerDataTypes.PlayerData, TestingTypes.MemoryWorld, { now: number })
    local started = startInstance(environment, nil)
    return started.playerData, started.world, started.time
end

return function(spec: SpecTypes.Spec)
    spec.test("a read value changed in place raises on a live server by default", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag() })
        playerData.loadAsync(USER)
        local held = playerData.read(USER, slice)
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
            local playerData = start(where)
            local loose = playerData.slice({ key = "loose", default = bag(), freezeValues = false })
            local kept = playerData.slice({ key = "kept", default = bag() })
            playerData.loadAsync(USER)
            local changed = pcall(function()
                local value = playerData.read(USER, loose)
                if value ~= nil then
                    value.items[1].count = 99
                end
            end)
            expect.equal(changed, environment == "live", `{environment}: the slice that turned it off`)
            local other = pcall(function()
                local value = playerData.read(USER, kept)
                if value ~= nil then
                    value.items[1].count = 99
                end
            end)
            expect.equal(other, false, `{environment}: the slice that did not`)
        end
    end)

    spec.test("in copy mode an operation changes its copy in place, and sharing is kept", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag() })
        local drop = playerData.operation({
            name = "Bag.dropFirst",
            slice = slice,
            run = function(data: Bag, _: nil): (Bag?, nil)
                table.remove(data.items, 1)
                return data, nil
            end,
        })
        playerData.loadAsync(USER)
        local before = playerData.read(USER, slice)
        expect.truthy(playerData.apply(USER, drop, nil).ok)
        local after = playerData.read(USER, slice)
        expect.truthy(before ~= nil and after ~= nil)
        if before ~= nil and after ~= nil then
            expect.equal(#after.items, 2)
            expect.equal(rawequal(after.items[1], before.items[2]), true, "the shifted item is the old table")
            expect.equal(rawequal(after.items[2], before.items[3]), true, "the shifted item is the old table")
            expect.equal(table.isfrozen(after.items), true, "what is new is frozen")
        end
    end)

    spec.test("in clone mode a forgotten clone raises and changes nothing", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag(), writes = "clone" })
        local forgot = playerData.operation({
            name = "Bag.forgot",
            slice = slice,
            run = function(data: Bag, _: nil): (Bag?, nil)
                data.items[1].count += 1
                return data, nil
            end,
        })
        local cloned = playerData.operation({
            name = "Bag.cloned",
            slice = slice,
            run = function(data: Bag, _: nil): (Bag?, nil)
                local items = table.clone(data.items)
                items[1] = { id = items[1].id, count = items[1].count + 1 }
                return { items = items }, nil
            end,
        })
        playerData.loadAsync(USER)
        local before = playerData.read(USER, slice)
        local refused = playerData.apply(USER, forgot, nil)
        expect.equal(refused.ok, false)
        expect.equal(if not refused.ok then refused.reason else nil, "Raised")
        expect.equal(rawequal(playerData.read(USER, slice), before), true, "nothing changed")
        expect.truthy(playerData.apply(USER, cloned, nil).ok)
        local after = playerData.read(USER, slice)
        if before ~= nil and after ~= nil then
            expect.equal(after.items[1].count, 2)
            expect.equal(rawequal(after.items[2], before.items[2]), true, "an untouched item is shared")
        end
    end)

    spec.test("an operation's writing mode overrides its slice's", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag(), writes = "clone" })
        local inPlace = playerData.operation({
            name = "Bag.inPlace",
            slice = slice,
            writes = "copy",
            run = function(data: Bag, _: nil): (Bag?, nil)
                data.items[1].count += 1
                return data, nil
            end,
        })
        playerData.loadAsync(USER)
        expect.truthy(playerData.apply(USER, inPlace, nil).ok)
        local after = playerData.read(USER, slice)
        expect.equal(if after ~= nil then after.items[1].count else nil, 2)
    end)

    spec.test("in Studio a copy over the threshold warns once per slice, naming clone mode", function(expect)
        local environments: { ControlTypes.Environment } = { "studio", "live" }
        for _, environment in environments do
            local where: ControlTypes.Environment = if environment == "studio" then "studio" else "live"
            local playerData, world, time = start(where)
            local slice = playerData.slice({ key = "bag", default = bag() })
            local slow = playerData.operation({
                name = "Bag.slow",
                slice = slice,
                run = function(data: Bag, _: nil): (Bag?, nil)
                    time.now += 0.002
                    data.items[1].count += 1
                    return data, nil
                end,
            })
            local quick = playerData.operation({
                name = "Bag.quick",
                slice = slice,
                run = function(data: Bag, _: nil): (Bag?, nil)
                    time.now += 0.0002
                    data.items[2].count += 1
                    return data, nil
                end,
            })
            playerData.loadAsync(USER)
            playerData.apply(USER, quick, nil)
            local quiet = #world.warnings
            playerData.apply(USER, slow, nil)
            playerData.apply(USER, slow, nil)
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
        local playerData, world = start("test")
        local slice = playerData.slice({ key = "bag", default = bag(), writes = "clone" })
        local same = playerData.operation({
            name = "Bag.same",
            slice = slice,
            run = function(data: Bag, _: nil): (Bag?, string)
                return data, "nothing to do"
            end,
        })
        local heard = 0
        playerData.changed(slice, function()
            heard += 1
        end)
        playerData.loadAsync(USER)
        local before = playerData.read(USER, slice)
        local updated = playerData.update(USER, slice, function(data: Bag): Bag?
            return data
        end)
        expect.truthy(updated.ok)
        local applied = playerData.apply(USER, same, nil)
        expect.equal(if applied.ok then applied.value else nil, "nothing to do", "the result still comes back")
        expect.equal(heard, 0, "no changed")
        expect.equal(rawequal(playerData.read(USER, slice), before), true, "the value is the same table")
        expect.equal(#world.failures, 0)
    end)

    spec.test("in copy mode a write equal to the old value is the old value and fires nothing", function(expect)
        local playerData = start("test")
        local slice = playerData.slice({ key = "bag", default = bag() })
        local heard = 0
        playerData.changed(slice, function()
            heard += 1
        end)
        playerData.loadAsync(USER)
        local before = playerData.read(USER, slice)
        local updated = playerData.update(USER, slice, function(data: Bag): Bag?
            data.items[1].count += 1
            data.items[1].count -= 1
            return data
        end)
        expect.truthy(updated.ok)
        expect.equal(heard, 0)
        expect.equal(rawequal(playerData.read(USER, slice), before), true)
    end)

    spec.test("an update refused by the inferred validator names the part that differs", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag() })
        playerData.loadAsync(USER)
        local result = playerData.update(USER, slice, function(data: Bag): Bag?
            local items = table.clone(data.items)
            items[2] = ({ id = "b", count = "two" } :: unknown) :: Item -- a wrong item, on purpose
            return { items = items }
        end)
        expect.equal(if result.ok then nil else result.reason, "Invalid")
        local detail = if result.ok then "" else tostring(result.detail)
        expect.truthy(string.find(detail, "items[2].count: a number expected, got a string", 1, true) ~= nil, detail)
    end)

    spec.test("in copy mode an edit that makes a cycle is refused, not walked for ever", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag() })
        playerData.loadAsync(USER)
        local result = playerData.update(USER, slice, function(data: Bag): Bag?
            local looped = (data :: unknown) :: { [string]: unknown } -- a Bag with a field more, on purpose
            looped.self = data
            return data
        end)
        expect.equal(if result.ok then nil else result.reason, "Invalid")
        expect.equal(playerData.read(USER, slice), bag())
    end)

    spec.test("in clone mode a live slice with its freeze off still gets a frozen value", function(expect)
        local playerData = start("live")
        local slice = playerData.slice({ key = "bag", default = bag(), freezeValues = false, writes = "clone" })
        playerData.loadAsync(USER)
        local result = playerData.update(USER, slice, function(data: Bag): Bag?
            -- A forgotten clone: changed in place, and the same table returned.
            data.items[1].count = 99
            return data
        end)
        expect.equal(if result.ok then nil else result.reason, "Raised", "the change in place raises")
        local held = playerData.read(USER, slice)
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
            local playerData, world, time = start(environment)
            local slice = playerData.slice({ key = "bag", default = bag() })
            playerData.loadAsync(USER)
            for count = 1, 30 do
                time.now += case.gap
                playerData.update(USER, slice, function(data: Bag): Bag?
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
