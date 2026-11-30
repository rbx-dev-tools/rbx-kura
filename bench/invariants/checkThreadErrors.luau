-- A thread that threw. Library code and the test game are not expected to throw in any scenario,
-- so each error is reported: it is either a defect of the library under an injected failure, or a
-- defect of the bench, and both need a look.
local InvariantTypes = require("./InvariantTypes")

local checkThreadErrors: InvariantTypes.Check = function(facts, report)
    report.metrics.threadErrors = #facts.failures
    for index, failure in facts.failures do
        if index > 5 then
            break
        end
        table.insert(report.violations, {
            id = "CHECK",
            rule = "a thread threw",
            t = failure.at,
            server = failure.owner,
            detail = string.sub(failure.message, 1, 300),
        })
    end
end

return checkThreadErrors
