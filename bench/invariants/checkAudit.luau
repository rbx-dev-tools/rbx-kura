-- I2 and I3: what the audit of a library lets a collector outside the game servers see. Only for a
-- library with an audit; the checker plays the collector.
--
-- I2, conservation: in a scenario where nothing is lost, the coins the audit reported for each
-- player add up to the coins the store holds for that player at rest.
-- I3, detection: when a bug of a build creates value, the audit shows it within a day: an
-- operation that is not a source of coins reports coins coming in, or an earn reports more than
-- an earn gives.
local GameFormat = require("../game/GameFormat")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkAudit: InvariantTypes.Check = function(facts, report)
    if not facts.adapter.capabilities.audit then
        return
    end
    local reported: { [number]: number } = {}
    local erased: { [number]: boolean } = {}
    local bugAt: number? = nil
    local shownAt: number? = nil
    for _, event in facts.events do
        local user, coins = event.user, event.amount or 0
        if event.kind == "audit" and user and event.id then
            reported[user] = (reported[user] or 0) + coins
            local unexplained = coins > 0 and not InvariantFormat.SOURCES[event.id]
            unexplained = unexplained or (event.id == "earn" and coins ~= GameFormat.EARN_COINS)
            if unexplained and shownAt == nil then
                shownAt = event.t
            end
        elseif event.kind == "bug" and bugAt == nil then
            bugAt = event.t
        elseif event.kind == "tool" and event.id == "erase" and user then
            erased[user] = true
        end
    end

    if facts.lossless then
        for _, user in sortedKeys(reported) do
            local data = facts.finalProfiles[user]
            local stored = if data then data.coins else 0
            if not erased[user] and stored ~= reported[user] then
                table.insert(report.violations, {
                    id = "I2",
                    rule = "the audit and the store disagree on the coins of a player",
                    t = facts.restAt,
                    user = user,
                    detail = `{reported[user]} coins by the audit, {stored} in the store`,
                })
            end
        end
    end

    if bugAt ~= nil and (shownAt == nil or shownAt - bugAt > InvariantFormat.AUDIT_DELAY_SECONDS) then
        table.insert(report.violations, {
            id = "I3",
            rule = "a bug created value and the audit did not show it within a day",
            t = bugAt,
            detail = if shownAt then `shown after {shownAt - bugAt} s` else "never shown",
        })
    end
end

return checkAudit
