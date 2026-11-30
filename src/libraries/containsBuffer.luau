-- Whether a value holds a buffer, at any depth. A buffer is the one mutable value a data store
-- keeps that table.freeze cannot freeze, so the core keeps buffers out of the live values it hands
-- out (docs/values.md, section 1). Call it on a value with no cycle.
local asTable = require("./asTable")

local function containsBuffer(value: unknown): boolean
    if type(value) == "buffer" then
        return true
    end
    local fields = asTable(value)
    if fields ~= nil then
        for _, item in fields do
            if containsBuffer(item) then
                return true
            end
        end
    end
    return false
end

return containsBuffer
