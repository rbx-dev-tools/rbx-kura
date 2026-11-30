-- What one Luau execution task runs on its Roblox server: the part of one role in every scenario
-- (`playRole`), played in a thread of its own so that the task ends as soon as the role is done
-- (`runApart` tells why that takes a thread). Returns every event line the role sent.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local playRole = require("./playRole")
local runApart = require("./runApart")

local function runRole(engine: CoreRunTypes.Engine, options: CoreRunTypes.Options): string
    return runApart(engine.services.tasks, CoreRunFormat.END_POLL_SECONDS, function(): string
        return playRole(engine, options)
    end)
end

return runRole
