-- Whether a save the game asks for is refused before anything is sent (requirement E6): a game
-- that calls `saveAsync` at every action must not empty the budget every player saves with. One
-- record gets `FORCED_SAVES_PER_MINUTE` of them, and none while the request budget has no room for
-- a save that carries changes (design 23.4). A refused save loses nothing: the changes stay in
-- memory and the periodic save, which nothing refuses, writes them. Releases, teleports and the
-- saves of the modules (a receipt, a transaction) do not come through here.
--
-- Counts the save when it is accepted.
local BudgetFormat = require("../budget/BudgetFormat")
local SessionTypes = require("./SessionTypes")

local function forcedSaveRefused(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    local now = context.services.clocks.clock()
    local asked = session.forcedSaves
    while asked[1] ~= nil and asked[1] <= now - BudgetFormat.WINDOW_SECONDS do
        table.remove(asked, 1)
    end
    if #asked >= BudgetFormat.FORCED_SAVES_PER_MINUTE or context.budget.waitFor("changed") > 0 then
        context.services.report.count("save.limited", 1)
        return true
    end
    table.insert(asked, now)
    return false
end

return forcedSaveRefused
