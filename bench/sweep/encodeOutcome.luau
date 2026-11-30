-- The outcome of one seed as one line of JSON, for a worker to hand to the sweep that started it.
-- Every number is written as `%.17g` text, which reads back as the same number, -0, infinities
-- and NaN included (JSON numbers cannot carry the last three), so the summary the sweep folds is
-- the one a single process would have folded. `decodeOutcome` reads it back.
local SweepTypes = require("./SweepTypes")
local asTable = require("../fakes/asTable")
local serde = require("@lune/serde")

-- A copy of the value with every number replaced by its exact text.
local function exact(value: unknown): unknown
    if type(value) == "number" then
        return string.format("%.17g", value)
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = exact(item)
    end
    return copy
end

local function encodeOutcome(outcome: SweepTypes.SeedOutcome): string
    return serde.encode("json", exact(outcome))
end

return encodeOutcome
