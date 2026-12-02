-- Adds a hook to the `allow` hooks of an instance (requirement A14), and returns the function that
-- takes it out again. `store.allow` and the `allow` of a slice handle share one list, so every
-- hook is asked in the order it was added, whichever of the two added it.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("../session/SessionTypes")
local addRemovable = require("../../libraries/addRemovable")

local function addAllowHook(context: SessionTypes.Context, hook: KuraTypes.AllowHook): KuraTypes.Cleanup
    return addRemovable(context.allowHooks, hook)
end

return addAllowHook
