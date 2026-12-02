-- Tells a permanent refusal of Studio from an outage (requirement A18): the check of one
-- instance, given the message of a data store call that raised. In Studio, a message that says
-- there is no access (`noAccessCause`) answers its cause, and the first one is warned with how to
-- fix it; the caller stops retrying. Anywhere else, and for any other message, it answers nil: a
-- refused call is an outage (P5). Never yields.
local ControlTypes = require("../control/ControlTypes")
local StorageFormat = require("./StorageFormat")
local noAccessCause = require("./noAccessCause")

local function createNoAccessCheck(
    environment: ControlTypes.Environment,
    warn: (message: string) -> ()
): (message: string) -> string?
    local warned = false
    return function(message: string): string?
        if environment ~= "studio" then
            return nil
        end
        local cause = noAccessCause(message)
        if cause ~= nil and not warned then
            warned = true
            warn(`the data stores refuse this server ({cause}): nothing is retried. {StorageFormat.NO_ACCESS_FIX}`)
        end
        return cause
    end
end

return createNoAccessCheck
