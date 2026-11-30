-- A number as text that reads back as the same number: `%.17g` keeps every bit of a double, and
-- `tonumber` reads back the texts it gives for -0, the infinities and NaN (`decodeOutcome.spec`).
local function exactNumber(value: number): string
    return string.format("%.17g", value)
end

return exactNumber
