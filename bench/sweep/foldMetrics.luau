-- Folds the measures of one seed into the summary of its scenario, each as `InvariantFormat.METRICS`
-- says: added up, the largest, or true when any seed's is. Both tables are seen by name, through
-- `asTable`; a measure or a field of the summary that is not of the type of its fold raises.
local InvariantFormat = require("../invariants/InvariantFormat")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function foldMetrics(summary: { [unknown]: unknown }, metrics: { [unknown]: unknown })
    for _, metric in InvariantFormat.METRICS do
        local value = metrics[metric.name]
        if metric.fold == "list" then
            continue
        elseif metric.fold == "any" then
            local folded = summary[metric.into]
            if type(folded) ~= "boolean" or type(value) ~= "boolean" then
                error(`measure {metric.name} or summary.{metric.into} is not a boolean`, 0)
            end
            summary[metric.into] = folded or value
        elseif metric.fold == "sum" or metric.fold == "max" then
            local folded = summary[metric.into]
            if type(folded) ~= "number" or type(value) ~= "number" then
                error(`measure {metric.name} or summary.{metric.into} is not a number`, 0)
            end
            summary[metric.into] = if metric.fold == "sum" then folded + value else math.max(folded, value)
        else
            exhaustiveMatch(metric.fold)
        end
    end
end

return foldMetrics
