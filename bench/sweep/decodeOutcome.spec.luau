local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local decodeOutcome = require("./decodeOutcome")
local encodeOutcome = require("./encodeOutcome")
local serde = require("@lune/serde")

local function sample(): SweepTypes.SeedOutcome
    return {
        scenario = "soup",
        seed = 7,
        violations = {
            { id = "P2", rule = "value left", t = 1 / 3, server = "A", user = 1234567890, detail = 'a "quoted"\nline' },
            { id = "T1", rule = "destroyed", t = 2.5, detail = "no server, no user" },
        },
        metrics = {
            staleWindows = { 0.1, -0, 5e-324 },
            maxStaleSeconds = -0,
            dataLostSeconds = math.huge,
            dataLostActions = 3,
            itemsLost = 0,
            coinsDuplicated = 2 ^ 53 + 2,
            coinsDestroyed = 1e300,
            coinsInTransit = 0,
            preparedAtRest = 0,
            loads = 12,
            loadFailures = 1,
            maxLoadSeconds = 0 / 0,
            kicks = 0,
            maxShutdownSeconds = -math.huge,
            shutdownsKilled = 0,
            erroredWrites = 1,
            erroredWritesRecognised = 0,
            recognisesOwnWrite = true,
            releasesMisreported = 0,
            releases = 4,
            threadErrors = 0,
            writeShare = 0.263,
            serverWriteShare = 1 / 6,
            throttled = 2,
        },
        seconds = 1234.5678901234567,
        steps = 98765,
        hostSeconds = 0.25,
    }
end

-- Equal, telling -0 from 0 and taking NaN as equal to itself.
local function same(a: number, b: number): boolean
    if a ~= a then
        return b ~= b
    end
    return a == b and (a ~= 0 or 1 / a == 1 / b)
end

return function(spec: SpecTypes.Spec)
    spec.test("reads back every number exactly, -0, infinities and NaN included", function(expect)
        local original = sample()
        local line = encodeOutcome(original)
        expect.truthy(string.find(line, "\n", 1, true) == nil, "one line")
        local back = decodeOutcome(line)
        expect.equal(back.scenario, "soup")
        expect.truthy(same(back.seed, 7) and same(back.seconds, original.seconds), "seed and seconds")
        expect.equal(#back.violations, 2, "two violations")
        expect.equal(back.violations[1].detail, original.violations[1].detail, "a detail with quotes and a newline")
        expect.equal(back.violations[1].user, 1234567890, "a user")
        expect.equal(back.violations[2].server, nil, "no server")
        expect.truthy(same(back.violations[1].t, 1 / 3), "a time")
        local windows = back.metrics.staleWindows
        expect.truthy(#windows == 3 and same(windows[2], -0) and same(windows[3], 5e-324), "the stale windows")
        expect.truthy(same(back.metrics.maxStaleSeconds, -0), "-0")
        expect.truthy(same(back.metrics.dataLostSeconds, math.huge), "infinity")
        expect.truthy(same(back.metrics.maxShutdownSeconds, -math.huge), "minus infinity")
        expect.truthy(same(back.metrics.maxLoadSeconds, 0 / 0), "NaN")
        expect.truthy(same(back.metrics.coinsDuplicated, 2 ^ 53 + 2), "a large integer")
        expect.equal(back.metrics.recognisesOwnWrite, true)
        expect.equal(encodeOutcome(back), line, "the same line again")
    end)

    spec.test("refuses a field it does not know, so nothing is dropped on the way", function(expect)
        local fields = serde.decode("json", encodeOutcome(sample()))
        fields.metrics.newMeasure = "1"
        local message = expect.fails(function()
            decodeOutcome(serde.encode("json", fields))
        end, "an unknown measure")
        expect.truthy(string.find(message, "newMeasure", 1, true), message)
        fields = serde.decode("json", encodeOutcome(sample()))
        fields.metrics.loads = nil
        expect.fails(function()
            decodeOutcome(serde.encode("json", fields))
        end, "a missing measure")
    end)

    spec.test("refuses an outcome cut short or of the wrong types, never reading it as clean", function(expect)
        local function broken(change: (fields: any) -> (), what: string)
            -- The decoded JSON, changed by hand as a broken worker could have written it.
            local fields: any = serde.decode("json", encodeOutcome(sample()))
            change(fields)
            expect.fails(function()
                decodeOutcome(serde.encode("json", fields))
            end, what)
        end
        broken(function(fields)
            fields.violations = nil
        end, "no violations")
        broken(function(fields)
            fields.violations = "none"
        end, "violations that are not a list")
        broken(function(fields)
            fields.violations[1].user = true
        end, "a user that is not a number")
        broken(function(fields)
            fields.violations[1].user = "someone"
        end, "a user that is not a number in text")
        broken(function(fields)
            fields.violations[1].server = 12
        end, "a server that is not a string")
        broken(function(fields)
            fields.metrics.staleWindows = nil
        end, "no stale windows")
        broken(function(fields)
            fields.metrics.recognisesOwnWrite = "true"
        end, "a boolean as text")
        expect.fails(function()
            decodeOutcome("[1, 2]")
        end, "a list")
        expect.fails(function()
            decodeOutcome("{not json")
        end, "not JSON")
    end)
end
