-- Which family of request budgets the engine counts a call against. The library's port reads
-- `GetRequestBudgetForRequestType` with the legacy types (`GetAsync`, `SetIncrementAsync`,
-- `UpdateAsync`), as `callCosts` and `startupBudgets` do; a production game (roworld, credited in
-- requirements section 0) reads `StandardRead` and `StandardWrite`, and the throttle codes name
-- those. This reads both families before and after each of a few `GetAsync` (without the cache),
-- `SetAsync` and `UpdateAsync` calls, each on a key of its own, and records which counters move:
-- in how many calls each one fell, and by how much in all. A type the engine does not know is
-- recorded as unreadable. Nine requests.
--
-- Nothing is asserted and the port is not changed before a run says which family moves
-- (docs/bench.md, question Q9). The budgets refill while a call runs (60 a minute for a server
-- with no player), so a counter can read one less than it cost, or more than before when nothing
-- drew on it: a counter the calls draw on falls in most of them, one they do not almost never.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local exhaustiveMatch = require("../../../../src/libraries/exhaustiveMatch")

type Kind = "GetAsync" | "SetAsync" | "UpdateAsync"

local KINDS: { Kind } = { "GetAsync", "SetAsync", "UpdateAsync" }

-- Every budget of both families the engine answers for; a type it raises on is left out.
local function readFamilies(engine: RealTypes.Engine): { [string]: number }
    local budgets: { [string]: number } = {}
    for _, requestType in RealFormat.FAMILY_TYPES do
        local ok, value = pcall(engine.budget, requestType)
        if ok and type(value) == "number" then
            budgets[requestType] = value
        end
    end
    return budgets
end

-- One call of `kind` on `key` of the store of the measurements.
local function callOnce(context: RealTypes.MeasureContext, kind: Kind, key: string, index: number)
    if kind == "GetAsync" then
        context.engine.getUncached(context.storeName, key)
    elseif kind == "SetAsync" then
        context.store:SetAsync(key, { n = index })
    elseif kind == "UpdateAsync" then
        context.store:UpdateAsync(key, function()
            return { n = index }
        end)
    else
        exhaustiveMatch(kind)
    end
end

local measurement: RealTypes.Measurement = {
    name = "budgetFamilies",
    question = "Q9",
    fake = "the fake has the legacy family only: GetAsync draws on GetAsync, SetAsync on SetIncrementAsync, "
        .. "UpdateAsync on UpdateAsync and SetIncrementAsync",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine = context.engine
        local start = readFamilies(engine)
        local unreadable: { string } = {}
        for _, requestType in RealFormat.FAMILY_TYPES do
            if start[requestType] == nil then
                table.insert(unreadable, requestType)
            end
        end

        local spent: { [string]: { [string]: number } } = {}
        local fell: { [string]: { [string]: number } } = {}
        local failures: { string } = {}
        for _, kind: Kind in KINDS do
            local total: { [string]: number } = {}
            local falls: { [string]: number } = {}
            for requestType in start do
                total[requestType], falls[requestType] = 0, 0
            end
            for index = 1, RealFormat.FAMILY_CALLS do
                local key = `budgetFamilies_{kind}_{index}`
                local before = readFamilies(engine)
                local ok, problem = pcall(function()
                    callOnce(context, kind, key, index)
                end)
                if not ok then
                    table.insert(failures, `{kind} {index}: {string.sub(tostring(problem), 1, 200)}`)
                end
                local after = readFamilies(engine)
                for requestType, budget in before do
                    local drawn = budget - (after[requestType] or budget)
                    total[requestType] += drawn
                    if drawn > 0 then
                        falls[requestType] += 1
                    end
                end
            end
            spent[kind], fell[kind] = total, falls
        end

        local parts: { string } = {}
        for _, kind: Kind in KINDS do
            local moved: { string } = {}
            for _, requestType in RealFormat.FAMILY_TYPES do
                local falls = fell[kind][requestType]
                if falls ~= nil and falls > 0 then
                    table.insert(moved, `{requestType} in {falls} (net {spent[kind][requestType]})`)
                end
            end
            local words = if #moved > 0 then table.concat(moved, ", ") else "nothing"
            table.insert(parts, `of {RealFormat.FAMILY_CALLS} {kind}, fell: {words}`)
        end
        local reading = table.concat(parts, "; ")
        if #unreadable > 0 then
            reading ..= `; unreadable: {table.concat(unreadable, ", ")}`
        end
        if #failures > 0 then
            reading ..= `; {#failures} calls raised`
        end
        return {
            reading = reading,
            fields = { start = start, fell = fell, spent = spent, unreadable = unreadable, failures = failures },
        }
    end,
}

return measurement
