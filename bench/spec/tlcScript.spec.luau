-- `spec/tlc.sh` judges a broken variant by the invariant its config names: it runs here with a
-- stand-in for Java that prints what TLC would, so the verdicts are checked without TLC. Needs
-- `sh` on the path (Git Bash on Windows, any shell on CI).
local SpecTypes = require("./SpecTypes")
local fs = require("@lune/fs")
local process = require("@lune/process")

local DIR = ".scratch/tlc-spec"

-- The exit code of `tlc.sh` on one config, with TLC answering `answer`.
local function verdict(config: string, answer: string): number
    fs.writeDir(DIR)
    local java = `{DIR}/java`
    fs.writeFile(java, `#!/bin/sh\nprintf '%s\\n' "{answer}"\n`)
    if process.os ~= "windows" then
        -- A file Lune writes is not executable, and `tlc.sh` runs JAVA as a command.
        process.exec("chmod", { "+x", java })
    end
    local result = process.exec("sh", { "spec/tlc.sh", config }, {
        env = {
            TLA2TOOLS = "tla2tools.jar",
            JAVA = `{process.cwd}/{java}`,
            TLC_OUT = `{process.cwd}/{DIR}/out`,
        },
    })
    return result.code
end

return function(spec: SpecTypes.Spec)
    spec.test("a broken variant passes when TLC breaks the invariant its config names", function(expect)
        expect.equal(verdict("broken/Session_WallClock.cfg", "Error: Invariant LeaseImpliesHolder is violated."), 0)
        expect.equal(verdict("broken/Transfer_SanityGift.cfg", "Error: Invariant NeverGiftDone is violated."), 0)
    end)

    spec.test("a broken variant fails on any other violation or a deadlock", function(expect)
        expect.equal(verdict("broken/Session_WallClock.cfg", "Error: Invariant TypeOK is violated."), 1, "TypeOK")
        expect.equal(verdict("broken/Session_WallClock.cfg", "Error: Deadlock reached."), 1, "deadlock")
        expect.equal(verdict("broken/Session_WallClock.cfg", "Model checking completed. No error has been found."), 1)
    end)
end
