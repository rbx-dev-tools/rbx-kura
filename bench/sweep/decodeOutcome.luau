-- Reads back a line written by `encodeOutcome`. It throws on anything it does not expect, a field
-- it does not know included: a measure added to the checks and not here must stop the sweep, not
-- vanish from the report of a sweep split over workers.
local InvariantTypes = require("../invariants/InvariantTypes")
local SweepTypes = require("./SweepTypes")
local asTable = require("../fakes/asTable")
local serde = require("@lune/serde")

local function decodeOutcome(line: string): SweepTypes.SeedOutcome
    local root = asTable(serde.decode("json", line))
    if root == nil then
        error("an outcome is not a JSON object", 0)
    end

    -- Reads the fields of `fields` one by one, and remembers which ones were read.
    local function reader(fields: { [unknown]: unknown }, where: string)
        local read: { [string]: boolean } = {}
        local self = {}
        function self.number(name: string): number
            read[name] = true
            local value = tonumber(fields[name])
            if value == nil then
                error(`{where}.{name} is not a number`, 0)
            end
            return value
        end
        function self.text(name: string): string
            read[name] = true
            local value = fields[name]
            if type(value) ~= "string" then
                error(`{where}.{name} is not a string`, 0)
            end
            return value
        end
        function self.optional(name: string): string?
            read[name] = true
            local value = fields[name]
            return if type(value) == "string" then value else nil
        end
        function self.boolean(name: string): boolean
            read[name] = true
            local value = fields[name]
            if type(value) ~= "boolean" then
                error(`{where}.{name} is not a boolean`, 0)
            end
            return value
        end
        function self.list(name: string): { unknown }
            read[name] = true
            local value = asTable(fields[name])
            local items: { unknown } = {}
            if value ~= nil then
                for index = 1, #value do
                    items[index] = value[index]
                end
            end
            return items
        end
        function self.object(name: string): { [unknown]: unknown }
            read[name] = true
            local value = asTable(fields[name])
            if value == nil then
                error(`{where}.{name} is not an object`, 0)
            end
            return value
        end
        function self.done()
            for key in fields do
                if type(key) ~= "string" or not read[key] then
                    error(`{where} has a field it should not: {tostring(key)}`, 0)
                end
            end
        end
        return self
    end

    local top = reader(root, "outcome")
    local violations: { InvariantTypes.Violation } = {}
    for index, item in top.list("violations") do
        local fields = asTable(item)
        if fields == nil then
            error(`violation {index} is not an object`, 0)
        end
        local field = reader(fields, `violation {index}`)
        local user = field.optional("user")
        table.insert(violations, {
            id = field.text("id"),
            rule = field.text("rule"),
            t = field.number("t"),
            server = field.optional("server"),
            user = if user then tonumber(user) else nil,
            detail = field.text("detail"),
        })
        field.done()
    end

    local fields = top.object("metrics")
    local measure = reader(fields, "metrics")
    local staleWindows: { number } = {}
    for index, window in measure.list("staleWindows") do
        local value = tonumber(window)
        if value == nil then
            error(`stale window {index} is not a number`, 0)
        end
        staleWindows[index] = value
    end
    local metrics: InvariantTypes.Metrics = {
        staleWindows = staleWindows,
        maxStaleSeconds = measure.number("maxStaleSeconds"),
        dataLostSeconds = measure.number("dataLostSeconds"),
        dataLostActions = measure.number("dataLostActions"),
        itemsLost = measure.number("itemsLost"),
        coinsDuplicated = measure.number("coinsDuplicated"),
        coinsDestroyed = measure.number("coinsDestroyed"),
        coinsInTransit = measure.number("coinsInTransit"),
        loads = measure.number("loads"),
        loadFailures = measure.number("loadFailures"),
        maxLoadSeconds = measure.number("maxLoadSeconds"),
        kicks = measure.number("kicks"),
        maxShutdownSeconds = measure.number("maxShutdownSeconds"),
        shutdownsKilled = measure.number("shutdownsKilled"),
        erroredWrites = measure.number("erroredWrites"),
        erroredWritesRecognised = measure.number("erroredWritesRecognised"),
        recognisesOwnWrite = measure.boolean("recognisesOwnWrite"),
        releasesMisreported = measure.number("releasesMisreported"),
        releases = measure.number("releases"),
        threadErrors = measure.number("threadErrors"),
    }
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
