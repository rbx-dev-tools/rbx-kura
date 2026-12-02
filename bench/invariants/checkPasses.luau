-- T7: a free trial never becomes a permanent good. Judged once the stores settled, on the grant of
-- the game pass (`GameFormat.PASS_PURCHASE` among the purchases): it is there only for a player the
-- platform sold the pass to, and it is there for every such player who was loaded after the
-- purchase. Granted twice is E2, which `checkReceipts` judges on every purchase id.
local GameFormat = require("../game/GameFormat")
local InvariantTypes = require("./InvariantTypes")

local checkPasses: InvariantTypes.Check = function(facts, report)
    -- The first sale of the pass to each player, and whether a load followed it.
    local boughtAt: { [number]: number } = {}
    local loadedAfter: { [number]: boolean } = {}
    local touched: { [number]: boolean } = {}
    for _, event in facts.events do
        local user = event.user
        if event.kind == "pass" and user then
            touched[user] = true
            if event.result == "owned" and boughtAt[user] == nil then
                boughtAt[user] = event.seq
            end
        elseif event.kind == "loaded" and user and boughtAt[user] ~= nil then
            loadedAfter[user] = true
        end
    end
    for user, data in facts.settled.profiles do
        local granted = data.purchases[GameFormat.PASS_PURCHASE] or 0
        local excused = facts.erasedAt[user] ~= nil or facts.restoredAt[user] ~= nil
        if granted > 0 and boughtAt[user] == nil and not excused then
            table.insert(report.violations, {
                id = "T7",
                rule = "a game pass nobody bought became a permanent good",
                t = facts.restAt,
                user = user,
                detail = if touched[user] then "the player only had a free trial" else "the player never had the pass",
            })
        elseif granted == 0 and loadedAfter[user] and not excused then
            table.insert(report.violations, {
                id = "T7",
                rule = "a game pass bought was never granted",
                t = facts.restAt,
                user = user,
                detail = "loaded after the purchase, and settled without the good of the pass",
            })
        end
    end
end

return checkPasses
