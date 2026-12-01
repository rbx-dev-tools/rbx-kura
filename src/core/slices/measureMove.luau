-- Measures the totals a move declares (requirement S6, design 30.4) on the slices it touches, by
-- key: its sources and its own slice, before the move or after the steps that drop what moved.
-- Each total is game code, run through the yield check (A12). Returns the numbers, or nil, why
-- not, and whether a measure yielded.
local PlayerDataTypes = require("../../PlayerDataTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function measureMove(
    name: string,
    step: PlayerDataTypes.Migration,
    slices: { [string]: unknown },
    detectYields: boolean
): ({ [string]: number }?, string?, boolean)
    local measured: { [string]: number } = {}
    local totals: { [string]: (slices: { [string]: unknown }) -> number } = step.totals or {}
    for total, measure in totals do
        local failure, value = callGame(detectYields, measure, slices)
        if failure ~= nil then
            return nil,
                `{name}: its total "{total}" {failureVerb(failure.kind)} {failure.traceback}`,
                failure.kind == "Yielded"
        elseif type(value) ~= "number" or value ~= value then
            return nil, `{name}: its total "{total}" measures no number`, false
        end
        measured[total] = value
    end
    return measured, nil, false
end

return measureMove
