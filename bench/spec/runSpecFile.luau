-- Starts one spec file in a thread of its own and returns its run, which the thread fills in as it
-- goes: the caller reads `phase` to know whether it finished. The file is loaded, must return a
-- function taking the spec table, and that function declares and runs its tests one by one.
--
-- The thread is the file's, never the caller's: a test that suspends its thread with nothing left
-- to resume it (a gate of the core resumed by no one) leaves this run `running` instead of
-- suspending the runner, whose main thread then no longer has anything to wait for. Lune used to
-- exit with 0 there, before the summary line.
local SpecTypes = require("./SpecTypes")
local createExpect = require("./createExpect")
local task = require("@lune/task")
local traceProblem = require("../../src/libraries/traceProblem")

local function runSpecFile(path: string, load: (path: string) -> unknown): SpecTypes.FileRun
    local run: SpecTypes.FileRun = {
        path = path,
        phase = "running",
        results = {},
        started = 0,
        current = nil,
        problem = nil,
    }
    local spec: SpecTypes.Spec = {
        test = function(name: string, body: (expect: SpecTypes.Expect) -> ())
            -- Once the file is over its results are read and counted: a test declared later, from a
            -- thread the file left behind, would fail unseen. Raised here, outside the xpcall
            -- below, the error reaches the thread that declared it, and Lune exits with 1.
            if run.phase ~= "running" then
                error(`the test "{name}" of {path} was declared after its file was over ({run.phase})`)
            end
            run.started += 1
            run.current = name
            local message: string? = nil
            local expect = createExpect()
            local ok = xpcall(function()
                body(expect)
            end, function(problem: unknown)
                message = tostring(problem)
            end)
            run.current = nil
            table.insert(run.results, { name = name, ok = ok, message = message })
        end,
    }
    task.spawn(function()
        local problem: string? = nil
        local ok = xpcall(function()
            local returned = load(path)
            if type(returned) ~= "function" then
                error(`{path} must return a function taking the spec table, not a {type(returned)}`)
            end
            -- `type` proved a function; Luau cannot narrow `unknown` to a signature, which is the
            -- contract of a spec file.
            local declare = returned :: (spec: SpecTypes.Spec) -> ()
            declare(spec)
        end, function(raised: unknown)
            problem = traceProblem(raised)
        end)
        -- A run the watchdog gave up on keeps the phase it was reported with.
        if run.phase == "running" then
            run.phase = if ok then "finished" else "raised"
            run.problem = problem
        end
    end)
    return run
end

return runSpecFile
