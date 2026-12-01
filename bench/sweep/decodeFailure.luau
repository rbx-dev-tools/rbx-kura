-- Reads back the failure a worker answers with (`runWorker`), strictly: a kind it does not know, a
-- field missing, of another type or not of that kind throws.
local SweepTypes = require("./SweepTypes")
local createFieldReader = require("../libraries/createFieldReader")
local decodeJson = require("../cloud/decodeJson")

local function decodeFailure(text: string): SweepTypes.RunFailure
    local fields = decodeJson(text)
    if fields == nil then
        error("a failure is not a JSON object", 0)
    end
    local field = createFieldReader(fields, "failure")
    local kind = field.text("kind")
    local scenario, seed = field.text("scenario"), field.number("seed")
    local failure: SweepTypes.RunFailure
    if kind == "runError" then
        failure = { kind = "runError", scenario = scenario, seed = seed, message = field.text("message") }
    elseif kind == "timeLimit" then
        failure = { kind = "timeLimit", scenario = scenario, seed = seed, seconds = field.number("seconds") }
    elseif kind == "heapLimit" then
        failure = { kind = "heapLimit", scenario = scenario, seed = seed, megabytes = field.number("megabytes") }
    elseif kind == "notAtRest" then
        local virtualSeconds = field.number("virtualSeconds")
        failure = { kind = "notAtRest", scenario = scenario, seed = seed, virtualSeconds = virtualSeconds }
    elseif kind == "died" then
        local code, errors = field.optionalNumber("code"), field.text("errors")
        failure = { kind = "died", scenario = scenario, seed = seed, code = code, errors = errors }
    elseif kind == "killed" then
        failure = { kind = "killed", scenario = scenario, seed = seed, afterSeconds = field.number("afterSeconds") }
    elseif kind == "unreadable" then
        local line, problem = field.text("line"), field.text("problem")
        failure = { kind = "unreadable", scenario = scenario, seed = seed, line = line, problem = problem }
    elseif kind == "wrongRun" then
        failure = {
            kind = "wrongRun",
            scenario = scenario,
            seed = seed,
            answeredScenario = field.text("answeredScenario"),
            answeredSeed = field.number("answeredSeed"),
        }
    elseif kind == "cannotStart" then
        local program, problem = field.text("program"), field.text("problem")
        failure = { kind = "cannotStart", scenario = scenario, seed = seed, program = program, problem = problem }
    elseif kind == "lostWorker" then
        failure = { kind = "lostWorker", scenario = scenario, seed = seed, problem = field.text("problem") }
    elseif kind == "neverRun" then
        failure = { kind = "neverRun", scenario = scenario, seed = seed }
    else
        error(`a failure of an unknown kind: {kind}`, 0)
    end
    field.done()
    return failure
end

return decodeFailure
