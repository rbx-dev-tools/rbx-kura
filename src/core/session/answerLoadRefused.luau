-- Tells the callers of `waitForLoadAsync` on an id that a load of it ended without a session
-- (requirement A23). A load its caller gave up (`cancelled` answered true: the player left, as
-- `bindPlayersAsync` and `loadAsync` define it) answers `Left`. Any other `Cancelled` tells nothing:
-- another load of the record took over, and its session will answer. Neither does `Held`, which
-- only the quiet load of a tool answers: the load of the player may follow. Every other reason is
-- the answer.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local answerLoadWaits = require("./answerLoadWaits")

local function answerLoadRefused(
    context: SessionTypes.Context,
    id: KuraTypes.Id,
    reason: KuraTypes.Reason,
    gaveUp: boolean,
    detail: string?
)
    if reason == "Cancelled" and gaveUp then
        answerLoadWaits(context, id, { ok = false, reason = "Left" }, nil)
    elseif reason ~= "Cancelled" and reason ~= "Held" then
        answerLoadWaits(context, id, { ok = false, reason = reason, detail = detail }, nil)
    end
end

return answerLoadRefused
