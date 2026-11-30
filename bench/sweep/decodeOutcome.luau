-- Reads back a line written by `encodeOutcome`, strictly: a field missing, of another type, or one
-- it does not know throws, so a measure added to the checks and not to `InvariantFormat.METRICS`
-- stops the sweep, and an answer cut short never reads as a clean run.
local InvariantFormat = require("../invariants/InvariantFormat")
local InvariantTypes = require("../invariants/InvariantTypes")
local SweepTypes = require("./SweepTypes")
local asTable = require("../../src/libraries/asTable")
local createFieldReader = require("../libraries/createFieldReader")
local decodeJson = require("../cloud/decodeJson")
local emptyMetrics = require("../invariants/emptyMetrics")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function decodeOutcome(line: string): SweepTypes.SeedOutcome
    local root = decodeJson(line)
    if root == nil then
        error("an outcome is not a JSON object", 0)
    end
    local top = createFieldReader(root, "outcome")

    local violations: { InvariantTypes.Violation } = {}
    for index, item in top.list("violations") do
        local fields = asTable(item)
        if fields == nil then
            error(`violation {index} is not an object`, 0)
        end
        local field = createFieldReader(fields, `violation {index}`)
        table.insert(violations, {
            id = field.text("id"),
            rule = field.text("rule"),
            t = field.number("t"),
            server = field.optionalText("server"),
            user = field.optionalNumber("user"),
            detail = field.text("detail"),
        })
        field.done()
    end

    -- Filled in by name, through a view of the same table: each value is checked to be of the
    -- type its fold reads, and `InvariantFormat.spec` holds those types to the fields of `Metrics`.
    local metrics = emptyMetrics()
    local slots = asTable(metrics) or {}
    local measure = createFieldReader(top.object("metrics"), "metrics")
    for _, metric in InvariantFormat.METRICS do
        if metric.fold == "list" then
            local values: { number } = {}
            for index, item in measure.list(metric.name) do
                local value = if type(item) == "string" then tonumber(item) else nil
                if value == nil then
                    error(`metrics.{metric.name}[{index}] is not a number`, 0)
                end
                table.insert(values, value)
            end
            slots[metric.name] = values
        elseif metric.fold == "any" then
            slots[metric.name] = measure.boolean(metric.name)
        elseif metric.fold == "sum" or metric.fold == "max" then
            slots[metric.name] = measure.number(metric.name)
        else
            return exhaustiveMatch(metric.fold)
        end
    end
    measure.done()

    local outcome: SweepTypes.SeedOutcome = {
        scenario = top.text("scenario"),
        seed = top.number("seed"),
        violations = violations,
        metrics = metrics,
        seconds = top.number("seconds"),
        steps = top.number("steps"),
        hostSeconds = top.number("hostSeconds"),
    }
    top.done()
    return outcome
end

return decodeOutcome
