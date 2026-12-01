-- The `renewals` measurement (requirement E10), played by every role at once: load a few records
-- of its own, hold them through several renewal periods with nothing changed, and send what the
-- request budgets of the server read meanwhile. The judge counts the renewals from the signals of
-- the core and fails the run on one that did not land: a throttle code shows as a save that
-- failed. The role ends on `releaseAsync`, a wait of the core.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local PlayerDataTypes = require("../../../src/PlayerDataTypes")

local SCENARIO = CoreRunFormat.RENEWALS
local REQUEST_TYPES = { "UpdateAsync", "SetIncrementAsync", "GetAsync" }

local function renewalsHolder(stage: CoreRunTypes.Stage)
    local first = CoreRunFormat.RENEWAL_FIRST_ID[stage.role]
    if first == nil then
        return
    end
    local function sample(label: string, held: number)
        local fields: CoreRunTypes.Fields = { label = label, held = held }
        for _, requestType in REQUEST_TYPES do
            fields[requestType] = stage.budget(requestType)
        end
        stage.emit(SCENARIO, "budget", fields)
    end

    sample("before", 0)
    local sessions: { PlayerDataTypes.Session } = {}
    for index = 0, CoreRunFormat.RENEWAL_RECORDS - 1 do
        local session = stage.load(SCENARIO, first + index)
        if session ~= nil then
            table.insert(sessions, session)
        end
    end
    sample("start", #sessions)
    local waited = 0
    while waited < CoreRunFormat.RENEWAL_HOLD_SECONDS do
        stage.wait(CoreRunFormat.RENEWAL_SAMPLE_SECONDS)
        waited += CoreRunFormat.RENEWAL_SAMPLE_SECONDS
        sample(if waited < CoreRunFormat.RENEWAL_HOLD_SECONDS then "sample" else "end", #sessions)
    end
    for _, session in sessions do
        stage.release(SCENARIO, session)
    end
end

return renewalsHolder
