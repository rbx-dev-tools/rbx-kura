-- A failed run as a sentence, for the list of failures at the end of a sweep's report.
local SweepTypes = require("./SweepTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function describeFailure(failure: SweepTypes.RunFailure): string
    if failure.kind == "runError" then
        return failure.message
    elseif failure.kind == "timeLimit" then
        return `abandoned after {math.floor(failure.seconds)} s of real time, past its limit`
    elseif failure.kind == "heapLimit" then
        return `abandoned at {math.floor(failure.megabytes)} MB of heap, past its limit`
    elseif failure.kind == "notAtRest" then
        return `the run did not come to rest in {failure.virtualSeconds} virtual seconds`
    elseif failure.kind == "died" then
        local code = if failure.code ~= nil then `with code {failure.code}` else "(no exit code came)"
        local errors = if failure.errors ~= "" then `; it wrote: {failure.errors}` else ""
        return `the worker ended {code} without answering{errors}`
    elseif failure.kind == "killed" then
        return `killed by the sweep after {math.floor(failure.afterSeconds)} s of real time: its run passed `
            .. "its limit and its own guard did not stop it"
    elseif failure.kind == "unreadable" then
        return `unreadable answer "{failure.line}": {failure.problem}`
    elseif failure.kind == "wrongRun" then
        return `the worker answered for {failure.answeredScenario}, seed {failure.answeredSeed}`
    elseif failure.kind == "cannotStart" then
        return `cannot start a worker with "{failure.program}": {failure.problem}`
    elseif failure.kind == "lostWorker" then
        return `the sweep lost its worker: {failure.problem}`
    elseif failure.kind == "neverRun" then
        return "never run: no worker of the sweep was left"
    else
        return exhaustiveMatch(failure.kind)
    end
end

return describeFailure
