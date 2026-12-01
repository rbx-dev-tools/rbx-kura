-- A number of microseconds (or bytes) as the report prints it: two decimals under 10, one under
-- 1 000, none above.
local function formatMicros(value: number): string
    local size = math.abs(value)
    if size < 10 then
        return string.format("%.2f", value)
    elseif size < 1000 then
        return string.format("%.1f", value)
    end
    return string.format("%.0f", value)
end

return formatMicros
