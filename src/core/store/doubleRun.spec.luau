-- The double run (requirement A11, design 20.1): an operation or an edit that reads a clock, a
-- random number, a counter it captured and changes, or an outside table it changes, gives two
-- different values on the same input. In the test world that raises, naming the function and the
-- first path that differs; on a live server with the check on it is reported and the first value
-- is kept; with the check off nothing is run twice.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local startInstance = require("../../../bench/spec/startInstance")

type Stats = { value: number }

local USER = 1234567890

-- Four impure runs, each the way a game writes one by mistake.
local function impureRuns(): { [string]: (data: Stats, _: nil) -> (Stats?, nil) }
    local counter = 0
    local seen: { number } = {}
    return {
        clock = function(_: Stats, _: nil): (Stats?, nil)
            return { value = os.clock() }, nil
        end,
        random = function(_: Stats, _: nil): (Stats?, nil)
            return { value = math.random() }, nil
        end,
        counter = function(_: Stats, _: nil): (Stats?, nil)
            counter += 1
            return { value = counter }, nil
        end,
        outsideTable = function(_: Stats, _: nil): (Stats?, nil)
            table.insert(seen, 1)
            return { value = #seen }, nil
        end,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("in the test world each impure operation raises, naming it and the path", function(expect)
        for name, run in impureRuns() do
            local started = startInstance("test", nil)
            local playerData = started.playerData
            local slice = playerData.slice({ key = "stats", default = { value = 0 } })
            local operation = playerData.operation({ name = `Stats.{name}`, slice = slice, run = run })
            playerData.loadAsync(USER)
            local message = expect.fails(function()
                playerData.apply(USER, operation, nil)
            end, name)
            expect.truthy(string.find(message, `"Stats.{name}"`, 1, true) ~= nil, message)
            expect.truthy(string.find(message, "the new value at value", 1, true) ~= nil, message)
            expect.equal(playerData.read(USER, slice), { value = 0 }, `{name}: nothing kept`)
        end
    end)

    spec.test("an impure edit raises in the test world too", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "stats", default = { value = 0 } })
        playerData.loadAsync(USER)
        local message = expect.fails(function()
            playerData.update(USER, slice, function(_: { value: number }): { value: number }?
                return { value = math.random() }
            end)
        end)
        expect.truthy(string.find(message, 'an update of slice "stats"', 1, true) ~= nil, message)
    end)

    spec.test("a result that differs is named as the result", function(expect)
        local started = startInstance("test", nil)
        local playerData = started.playerData
        local slice = playerData.slice({ key = "stats", default = { value = 0 } })
        local roll = playerData.operation({
            name = "Stats.roll",
            slice = slice,
            run = function(data: Stats, _: nil): (Stats?, number)
                return data, math.random()
            end,
        })
        playerData.loadAsync(USER)
        local message = expect.fails(function()
            playerData.apply(USER, roll, nil)
        end)
        expect.truthy(string.find(message, "the result", 1, true) ~= nil, message)
    end)

    spec.test("on a live server it is reported and the first value kept; off, nothing runs twice", function(expect)
        for _, on in { true, false } do
            local options: { [string]: unknown } = { doubleRun = on }
            local started = startInstance("live", options)
            local playerData = started.playerData
            local slice = playerData.slice({ key = "stats", default = { value = 0 } })
            local calls = 0
            local count = playerData.operation({
                name = "Stats.count",
                slice = slice,
                run = function(_: Stats, _: nil): (Stats?, nil)
                    calls += 1
                    return { value = calls }, nil
                end,
            })
            playerData.loadAsync(USER)
            expect.truthy(playerData.apply(USER, count, nil).ok)
            expect.equal(playerData.read(USER, slice), { value = 1 }, "the first run's value")
            expect.equal(calls, if on then 2 else 1)
            expect.equal(#started.world.failures, if on then 1 else 0)
        end
    end)

    spec.test("a pure operation passes the double run in every mode", function(expect)
        for _, writes in { "copy", "clone" } do
            local options: { [string]: unknown } = { writes = writes }
            local started = startInstance("test", options)
            local playerData = started.playerData
            local slice = playerData.slice({ key = "stats", default = { value = 0 } })
            local add = playerData.operation({
                name = "Stats.add",
                slice = slice,
                run = function(data: Stats, amount: number): (Stats?, number)
                    return { value = data.value + amount }, data.value + amount
                end,
            })
            playerData.loadAsync(USER)
            local applied = playerData.apply(USER, add, 3)
            expect.equal(if applied.ok then applied.value else nil, 3, writes)
            expect.equal(#started.world.failures, 0, writes)
        end
    end)
end
