-- The runner, in this process, on the fixtures that do not outlive their run: a file whose test
-- suspends its thread for ever, a file that throws outside any test, a file that returns no
-- function, a test declared once its file was over. The fixtures that hold Lune itself (a
-- `require` that never returns, a thread that throws after its test, a failing test declared half a
-- second late) run in a process of their own: `specCommand.spec.luau`.
local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")
local runSpecFiles = require("./runSpecFiles")
local specExitCode = require("./specExitCode")
local task = require("@lune/task")

local function run(load: (path: string) -> unknown): (SpecTypes.Summary, string)
    local written: { string } = {}
    local summary = runSpecFiles({ "fixture" }, {
        load = load,
        watchdogSeconds = 0.2,
        write = function(text: string)
            table.insert(written, text)
        end,
    })
    return summary, table.concat(written)
end

return function(spec: SpecTypes.Spec)
    spec.test("a test that never ends is reported after the watchdog, with the counts before it", function(expect)
        local summary, written = run(function(): unknown
            return require("./fixtures/blockedAfterFailures.spec")
        end)
        expect.equal(summary.files, 1, "files")
        expect.equal(summary.started, 4, "tests started")
        expect.equal(summary.passed, 1, "passed")
        expect.equal(summary.failed, 2, "failed")
        expect.equal(#summary.unfinished, 1, "unfinished files")
        expect.equal(summary.unfinished[1].phase, "timedOut", "phase")
        expect.equal(summary.unfinished[1].current, "never ends", "test it was in")
        expect.truthy(string.find(written, 'still suspended in the test "never ends"', 1, true), written)
        expect.equal(specExitCode(summary), SpecFormat.EXIT.unfinished, "exit code")
    end)

    spec.test("an error outside any test is reported with its stack and fails the run", function(expect)
        local summary, written = run(function(): unknown
            return require("./fixtures/raisesOutsideTest.spec")
        end)
        expect.equal(summary.passed, 1, "passed")
        expect.equal(summary.failed, 0, "failed")
        expect.equal(summary.unfinished[1].phase, "raised", "phase")
        local problem = summary.unfinished[1].problem or ""
        expect.truthy(string.find(problem, "raised between two tests", 1, true), problem)
        expect.truthy(string.find(problem, "runSpecFile", 1, true), `stack in {problem}`)
        expect.truthy(string.find(written, "an error escaped every test", 1, true), written)
        expect.equal(specExitCode(summary), SpecFormat.EXIT.unfinished, "exit code")
    end)

    spec.test("a file that returns no function did not finish", function(expect)
        local summary = run(function(): unknown
            return 5
        end)
        expect.equal(summary.unfinished[1].phase, "raised", "phase")
        local problem = summary.unfinished[1].problem or ""
        expect.truthy(string.find(problem, "must return a function", 1, true), problem)
    end)

    spec.test("a file that waits and is resumed finishes", function(expect)
        local summary = run(function(): unknown
            return function(inner: SpecTypes.Spec)
                inner.test("waits", function(innerExpect)
                    task.wait(0.05)
                    innerExpect.equal(1, 1)
                end)
            end
        end)
        expect.equal(summary.passed, 1, "passed")
        expect.equal(#summary.unfinished, 0, "unfinished files")
        expect.equal(specExitCode(summary), SpecFormat.EXIT.passed, "exit code")
    end)

    spec.test("a test declared after its file was over raises, and is not counted", function(expect)
        local kept: SpecTypes.Spec? = nil
        local summary = run(function(): unknown
            return function(inner: SpecTypes.Spec)
                kept = inner
            end
        end)
        local late = kept
        if late == nil then
            error("the file was never called")
        end
        local problem = expect.fails(function()
            late.test("late", function(innerExpect)
                innerExpect.equal(1, 2)
            end)
        end)
        expect.truthy(string.find(problem, 'the test "late"', 1, true), problem)
        expect.equal(summary.started, 0, "tests started")
        expect.equal(specExitCode(summary), SpecFormat.EXIT.passed, "the run itself had nothing to fail")
    end)
end
