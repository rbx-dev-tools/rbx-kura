-- How many violations of a report carry the requirement id, and, when given, the text in their rule.
local InvariantTypes = require("../invariants/InvariantTypes")

local function countViolations(report: InvariantTypes.Report, id: string, text: string?): number
    local count = 0
    for _, violation in report.violations do
        if violation.id == id and (text == nil or string.find(violation.rule, text, 1, true) ~= nil) then
            count += 1
        end
    end
    return count
end

return countViolations
