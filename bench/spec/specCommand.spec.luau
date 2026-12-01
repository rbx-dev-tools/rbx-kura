-- `lune run spec` (`.lune/spec.luau`, which has no spec next to it: the runner collects specs under
-- `bench` and `src` only), started in a process of its own on each fixture, read by its exit code
-- and its output as the check workflow reads it. Lune is found as the sweep finds its workers
-- (`luneProgram`).
local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")
local hasText = require("../libraries/hasText")
local luneProgram = require("../sweep/luneProgram")
local process = require("@lune/process")

local function runCommand(fixture: string): (number, string)
    local result = process.exec(luneProgram(nil), {
        "run",
        "spec",
        "--",
        "--root",
        "bench/spec/fixtures",
        "--watchdog",
        "1",
        fixture,
    })
    return result.code, result.stdout
end

return function(spec: SpecTypes.Spec)
    spec.test("a test that blocks its thread after failures exits with unfinished, not 0", function(expect)
        local code, output = runCommand("blockedAfterFailures")
        expect.equal(code, SpecFormat.EXIT.unfinished, output)
        expect.truthy(hasText(output, "1 passed, 2 failed, 1 unfinished, of 4 tests started in 1 files"), output)
        expect.truthy(hasText(output, "blockedAfterFailures.spec.luau (timedOut)"), output)
    end)

    spec.test("a spec file that never returns from its require exits with unfinished", function(expect)
        local code, output = runCommand("neverReturns")
        expect.equal(code, SpecFormat.EXIT.unfinished, output)
        expect.truthy(hasText(output, "neverReturns.spec.luau (timedOut)"), output)
    end)

    spec.test("an error outside any test exits with unfinished", function(expect)
        local code, output = runCommand("raisesOutsideTest")
        expect.equal(code, SpecFormat.EXIT.unfinished, output)
        expect.truthy(hasText(output, "raisesOutsideTest.spec.luau (raised)"), output)
    end)

    spec.test("a thread that throws after its test passed fails the run", function(expect)
        local code, output = runCommand("throwsAfterPassing")
        expect.equal(code, 1, output)
        expect.truthy(hasText(output, "1 passed, 0 failed"), output)
    end)

    spec.test("a failing test declared after its file returned fails the run", function(expect)
        local code, output = runCommand("declaresLate")
        expect.equal(code, 1, output)
        expect.truthy(hasText(output, "1 passed, 0 failed"), output)
    end)

    spec.test("a filter that matches nothing is refused", function(expect)
        local code = runCommand("noSuchFixture")
        expect.equal(code, SpecFormat.EXIT.refused)
    end)
end
