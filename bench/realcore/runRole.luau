-- What one Luau execution task runs on its Roblox server: the part of one role in every scenario
-- (`playRole`). Returns every event line the role sent.
--
-- A role of `DIRECT_ROLES` is played in the main thread of the task. Its last call is a wait of
-- the core (`releaseAsync`), so the task only completes if the core woke that thread through the
-- engine: this is the check of requirement E12 on a real server, where a task that does not
-- complete fails the run. The other roles are played in a thread of their own (`runApart`), as
-- before the gate of the core was fixed: they end on a data store read either way, and keeping
-- them apart keeps the scenarios judged even if the fix did not hold on the engine.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local playRole = require("./playRole")
local runApart = require("./runApart")

local function runRole(engine: CoreRunTypes.Engine, options: CoreRunTypes.Options): string
    if CoreRunFormat.DIRECT_ROLES[options.role] then
        return playRole(engine, options)
    end
    return runApart(engine.services.tasks, CoreRunFormat.END_POLL_SECONDS, function(): string
        return playRole(engine, options)
    end)
end

return runRole
