-- E2 and T5: nothing is granted twice, and a purchase answered PurchaseGranted is never lost.
-- Judged at rest: every receipt a server answered PurchaseGranted for must be in the player's
-- stored profile, exactly once. A purchase made before the player's record was erased went with it,
-- and one made before a restore went back with the data.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkReceipts: InvariantTypes.Check = function(facts, report)
    local judged: { [string]: boolean } = {}
    for _, event in facts.events do
        local id, user = event.id, event.user
        -- A restore brings back a version from before the grant, and keeps the purchase id (X2).
        local erased = if user then facts.erasedAt[user] or facts.restoredAt[user] else nil
        local kept = erased == nil or event.seq > erased
        if
            event.kind == "receipt"
            and event.result == "PurchaseGranted"
            and id
            and user
            and kept
            and not judged[id]
        then
            judged[id] = true
            local data = facts.finalProfiles[user]
            if data == nil or data.purchases[id] == nil then
                table.insert(report.violations, {
                    id = "T5",
                    rule = "answered PurchaseGranted, but the grant is not in the stored profile",
                    t = event.t,
                    server = event.server,
                    user = user,
                    detail = id,
                })
            end
        end
    end
    for _, user in sortedKeys(facts.finalProfiles) do
        local purchases = facts.finalProfiles[user].purchases
        for _, id in sortedKeys(purchases) do
            if purchases[id] > 1 then
                table.insert(report.violations, {
                    id = "E2",
                    rule = "a receipt was granted more than once",
                    t = facts.restAt,
                    user = user,
                    detail = `{id} granted {purchases[id]} times`,
                })
            end
        end
    end
end

return checkReceipts
