-- Constants of the spec runner (`.lune/spec.luau`).
local SpecFormat = {}

-- How long a spec file may stay suspended, in real seconds, before the watchdog reports it and the
-- run goes on to the next file. The slowest file of the suite, which starts sweep workers, takes
-- a few seconds; a file that waits longer waits on something that will not come.
SpecFormat.WATCHDOG_SECONDS = 120

-- How often the runner looks whether a suspended file has finished.
SpecFormat.POLL_SECONDS = 0.02

-- The exit codes of `lune run spec`. Any code but `passed` fails the check workflow.
SpecFormat.EXIT = {
    -- every file finished and every test passed
    passed = 0,
    -- every file finished, a test failed
    failed = 1,
    -- the command was refused: an unknown option, or no spec file to run
    refused = 2,
    -- a file did not finish: an error escaped every test, or the watchdog gave up on it
    unfinished = 3,
}

-- The folder a run of the whole suite skips, by its path from the repository root: its spec files
-- are run by a spec of their own. Only this path: a folder elsewhere that happens to share its
-- name, `fixtures` or another, is collected like any other.
SpecFormat.SKIPPED_PATH = "bench/spec/fixtures"

return SpecFormat
