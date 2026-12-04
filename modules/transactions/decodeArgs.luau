-- The arguments of a step read from the zone `tx`: a copy where every buffer is a string of the
-- same bytes again (`storableBytes`). Arguments are plain data, as a live value is, so an operation
-- that a record resolves from its key receives strings: a game that passed a buffer itself gets
-- it back as a string there. Pure; tables are copied, never changed in place.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function decodeArgs(value: unknown): unknown
    if type(value) == "buffer" then
        return buffer.tostring(value)
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = decodeArgs(item)
    end
    return copy
end

return decodeArgs
