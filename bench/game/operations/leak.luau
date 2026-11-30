-- A bug of a build: coins that nothing accounts for (scenario valueCreatingBug).
local GameTypes = require("../GameTypes")

local leak: GameTypes.Operation = function(data, args)
    data.coins += args.amount or 0
    data.rev += 1
    return true
end

return leak
