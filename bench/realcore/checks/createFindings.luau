-- What the checks of one scenario write into. The verdict follows from what was written: a
-- failure makes it "fail", whatever else was found; a doubt without a failure makes it
-- "inconclusive" (an event is missing, or two clocks are too close to order); otherwise "pass".
local CoreRunTypes = require("../CoreRunTypes")

local function createFindings(scenario: string): CoreRunTypes.Findings
    local failures: { string } = {}
    local doubts: { string } = {}
    local notes: { string } = {}
    local measures: { [string]: number } = {}

    return {
        fail = function(text: string)
            table.insert(failures, text)
        end,
        doubt = function(text: string)
            table.insert(doubts, text)
        end,
        note = function(text: string)
            table.insert(notes, text)
        end,
        measure = function(name: string, value: number)
            measures[name] = value
        end,
        report = function(): CoreRunTypes.ScenarioReport
            local verdict: CoreRunTypes.Verdict = "pass"
            if #failures > 0 then
                verdict = "fail"
            elseif #doubts > 0 then
                verdict = "inconclusive"
            end
            return {
                scenario = scenario,
                verdict = verdict,
                failures = failures,
                doubts = doubts,
                notes = notes,
                measures = measures,
            }
        end,
    }
end

return createFindings
