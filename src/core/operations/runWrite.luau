-- Runs one function of the game (an operation's `run`, an edit) on a value of a slice, in the
-- slice's writing mode (requirement A10, design 19.2), and with the double run when it is on
-- (A11, design 20.1). Commits nothing; the caller runs it inside `callGame`.
--
-- - `copy`: the function gets a private deep copy that remembers where each table came from, may
--   change it in place and return it; every table of the result equal to the one it was copied
--   from is then replaced by that old table (`restoreByOrigin`), so an untouched subtree keeps
--   its identity wherever it moved, and a value equal to the old one is the old one itself.
-- - `clone`: the function gets the frozen value itself and clones along the path it changes; a
--   forgotten clone raises on the frozen table. The value is frozen here when a live game turned
--   the freeze of its slice off: unfrozen, a change in place returning the same table would look
--   like no change at all, and be saved unchecked.
--
-- The double run calls the function a second time on the same input (a second copy, or the same
-- frozen value) and compares the two new values and the two results deeply: randomness, a clock,
-- or state the run captured and changed show as a difference. The first run's value is the one
-- kept. A copy-mode run is timed, copy and restoration included, for the Studio warning.
local ControlTypes = require("../control/ControlTypes")
local OperationTypes = require("./OperationTypes")
local copyWithOrigins = require("../../libraries/copyWithOrigins")
local deepFreeze = require("../../libraries/deepFreeze")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local findDifference = require("../../libraries/findDifference")
local restoreByOrigin = require("../../libraries/restoreByOrigin")

local function runOnce(
    settings: OperationTypes.WriteSettings,
    run: OperationTypes.Run,
    old: unknown,
    args: unknown
): (unknown, unknown)
    local writes: ControlTypes.Writes = settings.writes
    if writes == "clone" then
        deepFreeze(old)
        return run(old, args)
    elseif writes == "copy" then
        local origins: { [unknown]: unknown } = {}
        local new, result = run(copyWithOrigins(old, origins), args)
        if new ~= nil then
            new = restoreByOrigin(new, origins)
        end
        return new, result
    end
    exhaustiveMatch(writes)
    return nil, nil
end

local function runWrite(
    settings: OperationTypes.WriteSettings,
    run: OperationTypes.Run,
    old: unknown,
    args: unknown
): OperationTypes.Written
    local started = settings.clock()
    local new, result = runOnce(settings, run, old, args)
    local seconds = if settings.writes == "copy" then settings.clock() - started else nil
    local difference: string? = nil
    if settings.doubleRun then
        local again, againResult = runOnce(settings, run, old, args)
        local path = findDifference(new, again)
        if path ~= nil then
            difference = if path == "(root)" then "the new value" else `the new value at {path}`
        else
            path = findDifference(result, againResult)
            if path ~= nil then
                difference = if path == "(root)" then "the result" else `the result at {path}`
            end
        end
    end
    return { new = new, result = result, seconds = seconds, difference = difference }
end

return runWrite
