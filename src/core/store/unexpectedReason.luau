-- What the store does with a reason one of its calls answered against the type of that call
-- (requirement A13, `narrowReason`): a bug of the library. In tests it raises, so every spec and
-- every sweep that reaches the path fails; elsewhere it is reported and the game goes on.
local SessionTypes = require("../session/SessionTypes")

local function unexpectedReason(context: SessionTypes.Context): (message: string) -> ()
    return function(message: string)
        if context.environment == "test" then
            error(message, 0)
        end
        context.raise(message)
    end
end

return unexpectedReason
