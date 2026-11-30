-- Freezes a value and every table inside it, so a change in place raises. Used on every value
-- handed out in Studio and in tests (design 9.1).
local asTable = require("./asTable")

local function deepFreeze(value: unknown)
    local fields = asTable(value)
    if fields ~= nil and not table.isfrozen(fields) then
        table.freeze(fields)
        for _, item in fields do
            deepFreeze(item)
        end
    end
end

return deepFreeze
