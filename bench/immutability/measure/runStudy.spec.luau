local ImmutTypes = require("../ImmutTypes")
local SpecTypes = require("../../spec/SpecTypes")
local runStudy = require("./runStudy")

-- A variant over a tiny plan, whose rounds take a fixed time: the driver's order and records, not
-- the study's numbers. Every run is counted.
local function fakeVariant(name: string, calls: { string }, roundSeconds: number): ImmutTypes.Variant
    local function measure(row: string, option: string): ImmutTypes.Measure
        return {
            group = "inventory",
            row = row,
            option = option,
            run = function()
                table.insert(calls, `{name} {row} {option}`)
            end,
        }
    end
    return {
        name = name,
        buildPlan = function(): ImmutTypes.Plan
            return {
                items = 3,
                tables = 7,
                buildMs = 1,
                freezeMs = 0.5,
                measures = { measure("r1", "A"), measure("r2", "C") },
            }
        end,
        timeRound = function(run: () -> (), batch: number): (number, number)
            for _ = 1, batch do
                run()
            end
            return roundSeconds, 0.5
        end,
        spin = function(count: number): number
            return count
        end,
        observeSemantics = function(): { ImmutTypes.Check }
            return { { what = "a fact", ok = true, detail = "yes" } }
        end,
    }
end

local function kinds(records: { any }): { [string]: number }
    local counted: { [string]: number } = {}
    for _, record in records do
        counted[record.kind] = (counted[record.kind] or 0) + 1
    end
    return counted
end

return function(spec: SpecTypes.Spec)
    spec.test("every variant is described, probed, checked and timed; the shapes come once", function(expect)
        local calls: { string } = {}
        local records: { any } = {} -- the records are read by field below
        local variants = { fakeVariant("plain", calls, 0.02), fakeVariant("native", calls, 0.01) }
        local now = 0
        runStudy(variants, {
            rounds = 4,
            task = 2,
            deadline = nil,
            clock = function(): number
                now += 1
                return now
            end,
        }, function(record: unknown)
            table.insert(records, record)
        end)
        expect.equal(kinds(records), { meta = 2, probe = 2, check = 2, shape = 9, time = 4, ["end"] = 1 })
        expect.equal(records[1].variant, "plain")
        expect.equal(records[2].tables, 7)
        local times: { any } = {}
        for _, record in records do
            if record.kind == "time" then
                table.insert(times, record)
            end
        end
        expect.equal(times[1].variant, "plain")
        expect.equal(times[2].variant, "native")
        expect.equal(times[2].row, "r1")
        expect.equal(#times[1].rounds, 4, "one value per round")
        expect.equal(times[1].rounds[1], 0.02 / times[1].batch * 1e6, "microseconds per operation")
        expect.equal(times[1].heap[1], 0.5 * 1024 / times[1].batch, "bytes per operation")
        expect.equal(times[1].task, 2)
        expect.equal(records[#records].stopped, nil)
    end)

    spec.test("the batch makes a round last about the target, the same for every variant", function(expect)
        local calls: { string } = {}
        local records: { any } = {}
        runStudy({ fakeVariant("plain", calls, 0.005), fakeVariant("native", calls, 0.001) }, {
            rounds = 1,
            task = 1,
            deadline = nil,
            clock = os.clock,
        }, function(record: unknown)
            table.insert(records, record)
        end)
        for _, record in records do
            if record.kind == "time" then
                expect.equal(record.batch, 4, `{record.variant}: 0.005 s for one run, 0.02 s wanted`)
            end
        end
    end)

    spec.test("no measure starts past the deadline, and the end says so", function(expect)
        local calls: { string } = {}
        local records: { any } = {}
        local now = 0
        runStudy({ fakeVariant("plain", calls, 0.02) }, {
            rounds = 1,
            task = 1,
            deadline = 5,
            clock = function(): number
                now += 1
                return now
            end,
        }, function(record: unknown)
            table.insert(records, record)
        end)
        expect.equal(kinds(records).time, nil)
        expect.truthy(string.find(records[#records].stopped, "before measure 1 of 2", 1, true), "stopped")
    end)
end
