-- Runs one conformance case on the real service and gives its record. A case that needs what only
-- a fake has, or that waits longer than a task may run, is skipped with the reason. A case runs in
-- its own thread, so one that never returns is reported and does not take the others with it.
local ConformanceTypes = require("../ConformanceTypes")
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")
local createExpect = require("../../spec/createExpect")

local function runCase(
    engine: RealTypes.Engine,
    harness: ConformanceTypes.Harness,
    case: ConformanceTypes.Case,
    errors: { RealTypes.SeenError }
): RealTypes.CaseRecord
    local function skipped(reason: string): RealTypes.CaseRecord
        return { kind = "case", name = case.name, status = "skipped", message = reason, seconds = 0, errors = {} }
    end
    if #case.needs > 0 then
        return skipped(`needs {table.concat(case.needs, " and ")}, which only a fake has`)
    end
    if case.slow then
        return skipped("slow: it waits longer than the 300 seconds a task may run")
    end

    local started = engine.clock()
    local finished, ok = false, false
    local message: string? = nil
    engine.spawn(function()
        ok = xpcall(function()
            case.run(harness, createExpect())
        end, function(problem: unknown)
            message = string.sub(tostring(problem), 1, RealFormat.MESSAGE_LENGTH)
        end)
        finished = true
    end)
    while not finished and engine.clock() - started < RealFormat.CASE_TIMEOUT_SECONDS do
        engine.wait(0.25)
    end
    if not finished then
        ok = false
        message = `still running after {RealFormat.CASE_TIMEOUT_SECONDS} seconds`
    end

    return {
        kind = "case",
        name = case.name,
        status = if ok then "pass" else "fail",
        message = if ok then nil else message,
        seconds = math.floor((engine.clock() - started) * 10 + 0.5) / 10,
        errors = table.clone(errors),
    }
end

return runCase
