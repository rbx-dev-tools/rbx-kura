-- Runs the game's `beforeSave` hooks of the instance for one record (requirement A27, design
-- 31.8), while its session is still held: what a hook changes goes through `apply`, `update` or
-- `applyAll` as any change does (the slice's checks, `allow`, value through operations) and
-- fires `changed`, and the save about to leave carries it. `last` is true for the save that ends
-- the session here: a release, a teleport, the shutdown, and `reason` then says why (A30). A hook is game code (A12): one that
-- raises or yields is reported and stops neither the others nor the save. Nothing runs for a
-- session that is not held, so a hook never runs twice for one release.
local SessionTypes = require("./SessionTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function runSaveHooks(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    last: boolean,
    reason: SessionTypes.ReleaseReason?
)
    if session.state ~= "Held" or #context.saveHooks == 0 then
        return
    end
    for _, hook in table.clone(context.saveHooks) do
        local failure = callGame(context.detectYields, hook, session.id, last, if last then reason else nil)
        if failure ~= nil then
            context.raise(`a beforeSave hook of the instance {failureVerb(failure.kind)}: {failure.traceback}`)
        end
    end
end

return runSaveHooks
