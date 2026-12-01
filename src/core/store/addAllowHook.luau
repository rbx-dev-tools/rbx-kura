-- Adds a hook to the `allow` hooks of an instance (requirement A14), and returns the function that
-- takes it out again. `playerData.allow` and the `allow` of a slice handle share one list, so every
-- hook is asked in the order it was added, whichever of the two added it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")

local function addAllowHook(context: SessionTypes.Context, hook: PlayerDataTypes.AllowHook): PlayerDataTypes.Cleanup
    table.insert(context.allowHooks, hook)
    return function()
        local index = table.find(context.allowHooks, hook)
        if index ~= nil then
            table.remove(context.allowHooks, index)
        end
    end
end

return addAllowHook
