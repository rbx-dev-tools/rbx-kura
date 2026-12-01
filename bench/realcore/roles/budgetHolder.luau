-- The `budgetHold` measurement (requirement E3), played by a role of its own whose core is given
-- the budget port of its server: load some records, hold them for as long as a task lasts with
-- nothing changed, and send what the request budgets read meanwhile. A task has no player and the
-- role sets a reserve of `BUDGET_RESERVE`, so the allowance of the library is under what its
-- renewals take and every periodic save waits as long as the lease allows:
-- the judge measures the stretch on a real server, counts the waits, and fails the run on a save
-- that did not land. Ten minutes are two runs: Open Cloud stops a task at 300 seconds.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local PlayerDataTypes = require("../../../src/PlayerDataTypes")

local SCENARIO = CoreRunFormat.BUDGET_HOLD
local REQUEST_TYPES = { "UpdateAsync", "SetIncrementAsync", "GetAsync" }

local function budgetHolder(stage: CoreRunTypes.Stage)
    local function sample(label: string, held: number)
        local fields: CoreRunTypes.Fields = { label = label, held = held }
        for _, requestType in REQUEST_TYPES do
            fields[requestType] = stage.budget(requestType)
        end
        stage.emit(SCENARIO, "budget", fields)
    end

    sample("before", 0)
    local sessions: { PlayerDataTypes.Session } = {}
    for index = 0, CoreRunFormat.BUDGET_RECORDS - 1 do
        local session = stage.load(SCENARIO, CoreRunFormat.BUDGET_FIRST_ID + index)
        if session ~= nil then
            table.insert(sessions, session)
        end
    end
    sample("start", #sessions)
    local waited = 0
    while waited < CoreRunFormat.BUDGET_HOLD_SECONDS do
        stage.wait(CoreRunFormat.BUDGET_SAMPLE_SECONDS)
        waited += CoreRunFormat.BUDGET_SAMPLE_SECONDS
        sample(if waited < CoreRunFormat.BUDGET_HOLD_SECONDS then "sample" else "end", #sessions)
    end
    for _, session in sessions do
        stage.release(SCENARIO, session)
    end
end

return budgetHolder
