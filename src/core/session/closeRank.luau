-- What a shutdown would lose of a record if its release never landed (E4, design 7.7): what a
-- release with no turn yet is ranked by. `value` goes first: a zone of a plug-in changed (a
-- transaction resolved, a transfer sent or credited), a slice that declares valuables
-- changed since the last confirmed save (an item or coins moved in or out, the steps of a decided
-- transaction applied), or a save of the session has an unknown outcome, which the release
-- settles. `progress` next: another slice changed, or a slice has a `beforeSave` collector, which
-- may change it at the save itself. `lock` last: the release only lifts the lock, and the next
-- server waits out the lease instead.
--
-- Losing the change of a `value` record breaks no guarantee (its last save stands whole, and a
-- transaction left pending is resolved at its next load from the decision key, T2), but it undoes
-- a move the player saw happen, and leaves a transaction for the next owner to finish.
local SessionTypes = require("./SessionTypes")

local function closeRank(context: SessionTypes.Context, session: SessionTypes.Session): SessionTypes.CloseRank
    if #session.unresolved > 0 then
        return "value"
    end
    -- A zone a plug-in replaced since the last confirmed write (a transaction resolved or asked
    -- to abort, a transfer sent or credited): compared by its JSON when the table differs, since
    -- a plug-in may put back an equal one.
    local function differs(now: unknown, saved: unknown): boolean
        local json = context.services.json
        if rawequal(now, saved) then
            return false
        elseif json == nil then
            return true
        end
        local okNow, textNow = pcall(json.encode, now)
        local okSaved, textSaved = pcall(json.encode, saved)
        return not (okNow and okSaved and textNow == textSaved)
    end
    for name, zone in session.zones do
        if differs(zone, session.savedZones[name]) then
            return "value"
        end
    end
    for name, saved in session.savedZones do
        if session.zones[name] == nil and differs(nil, saved) then
            return "value"
        end
    end
    local changed = false
    for key, at in session.changed do
        if at >= session.savedRevision then
            local entry = context.slices.slices[key]
            if entry ~= nil and next(entry.valuables) ~= nil then
                return "value"
            end
            changed = true
        end
    end
    if changed then
        return "progress"
    end
    for _, collectors in context.collectors do
        if #collectors > 0 then
            return "progress"
        end
    end
    return "lock"
end

return closeRank
