-- A report as text, for its digest (`fingerprintRun`): every violation in the order the checker
-- sorted them, then every measure of `InvariantFormat.METRICS`, in its order, as "name value".
-- Every number is written exactly. A measure that is not of the type its fold reads raises.
local InvariantFormat = require("../invariants/InvariantFormat")
local InvariantTypes = require("../invariants/InvariantTypes")
local asTable = require("../../src/libraries/asTable")
local exactNumber = require("../libraries/exactNumber")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function reportText(report: InvariantTypes.Report): string
    local lines: { string } = {}
    for _, violation in report.violations do
        table.insert(
            lines,
            table.concat({
                violation.id,
                violation.rule,
                exactNumber(violation.t),
                violation.server or "-",
                if violation.user then exactNumber(violation.user) else "-",
                violation.detail,
            }, "|")
        )
    end
    local measures = asTable(report.metrics) or {}
    for _, metric in InvariantFormat.METRICS do
        local value = measures[metric.name]
        local text: string
        if metric.fold == "list" then
            local items: { string } = {}
            local list = asTable(value) or {}
            for index = 1, #list do
                local item = list[index]
                if type(item) ~= "number" then
                    error(`measure {metric.name}[{index}] is not a number`, 0)
                end
                table.insert(items, exactNumber(item))
            end
            text = table.concat(items, ",")
        elseif metric.fold == "any" then
            if type(value) ~= "boolean" then
                error(`measure {metric.name} is not a boolean`, 0)
            end
            text = tostring(value)
        elseif metric.fold == "sum" or metric.fold == "max" then
            if type(value) ~= "number" then
                error(`measure {metric.name} is not a number`, 0)
            end
            text = exactNumber(value)
        else
            return exhaustiveMatch(metric.fold)
        end
        table.insert(lines, `{metric.name} {text}`)
    end
    return table.concat(lines, "\n")
end

return reportText
