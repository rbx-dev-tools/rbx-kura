-- Whether an option may be set at a scope (design 18.1).
local ControlTypes = require("./ControlTypes")

local function takesScope(option: ControlTypes.Option, scope: ControlTypes.Scope): boolean
    for _, allowed in option.scopes do
        if allowed == scope then
            return true
        end
    end
    return false
end

return takesScope
