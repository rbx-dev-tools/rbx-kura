-- Runs the spec files given, one after the other, writes the result of each test as it goes and
-- returns the counts. Each file runs in its own thread (`runSpecFile`); this thread only ever
-- yields in `task.wait`, so Lune is always the one that resumes it and the run always reaches its
-- end. A file still suspended after `watchdogSeconds` is reported, with the test it was in, and
-- left behind; an error that escaped every test is reported with its stack.
local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")
local runSpecFile = require("./runSpecFile")
local task = require("@lune/task")

-- Every line of a message under the line that names it.
local function indent(text: string?): string
    return (string.gsub(text or "", "\n", "\n        "))
end

local function runSpecFiles(paths: { string }, options: SpecTypes.RunOptions): SpecTypes.Summary
    local summary: SpecTypes.Summary = { files = 0, started = 0, passed = 0, failed = 0, unfinished = {} }
    for _, path in paths do
        summary.files += 1
        options.write(`{path}\n`)
        local run = runSpecFile(path, options.load)
        local waited = 0
        while run.phase == "running" and waited < options.watchdogSeconds do
            waited += task.wait(SpecFormat.POLL_SECONDS)
        end
        if run.phase == "running" then
            run.phase = "timedOut"
        end
        -- Read once: a thread left behind may still add to the run.
        local results = table.clone(run.results)
        summary.started += run.started
        for _, result in results do
            if result.ok then
                summary.passed += 1
                options.write(`  ok    {result.name}\n`)
            else
                summary.failed += 1
                options.write(`  FAIL  {result.name}\n        {indent(result.message)}\n`)
            end
        end
        local phase: SpecTypes.FilePhase = run.phase
        if phase == "finished" then
            continue
        elseif phase == "raised" then
            options.write(`  UNFINISHED  an error escaped every test:\n        {indent(run.problem)}\n`)
        elseif phase == "timedOut" then
            local within = if run.current then `in the test "{run.current}"` else "outside any test"
            options.write(
                `  UNFINISHED  still suspended {within} after {string.format("%.1f", waited)} s: `
                    .. "it waits on something nothing will resume\n"
            )
        elseif phase == "running" then
            error("a run left running after its watchdog")
        else
            exhaustiveMatch(phase)
        end
        table.insert(summary.unfinished, run)
    end
    return summary
end

return runSpecFiles
