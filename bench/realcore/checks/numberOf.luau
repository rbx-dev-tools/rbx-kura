-- A field of an event when it is a number, or nil.
local CoreRunTypes = require("../CoreRunTypes")

local function numberOf(fields: CoreRunTypes.Fields, name: string): number?
    local value = fields[name]
    return if type(value) == "number" then value else nil
end

return numberOf
