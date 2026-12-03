-- Removes the mark of a teleport that sent nobody (requirement A34, design 35.4). The write of a
-- teleport releases the record and marks the released owner `handoff`, so that the destination
-- keeps the data. When a release is asked for while that write is away (the player left, the
-- server closes), the player is not sent: the mark would make their next join keep the data of
-- this visit. The release that follows in the lane therefore sends this write. Yields.
--
-- One conditional write, which is not an owner write (A20): it cancels unless the key is still the
-- record this session released, free, at the same epoch, its last write this session's, and
-- marked. A later owner, an erasure or a record of another kind is left as it is. A call that
-- fails leaves the mark: the player's next join keeps their data once, as after a teleport whose
-- player never arrived (design 35.4, Limits). It is counted and warned.
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local foldClock = require("../record/foldClock")
local readRecord = require("../record/readRecord")
local writeRecord = require("../record/writeRecord")

local function dropHandoff(context: SessionTypes.Context, session: SessionTypes.Session)
    local services = context.services
    local seconds = SessionFormat.CALL_TIMEOUT_SECONDS
    local closeStart = context.closeStart
    if closeStart ~= nil then
        seconds = math.min(seconds, SessionFormat.CLOSE_BUDGET_SECONDS - (services.clocks.clock() - closeStart.clock))
    end
    if seconds <= 0 then
        services.report.count("teleport.markKept", 1)
        return
    end
    local seen = { dropped = false }
    context.budget.spend()
    local answer = callWithin(
        services.tasks.spawn,
        services.tasks.delay,
        services.tasks.resume,
        seconds,
        function(): boolean
            session.store:UpdateAsync(session.name.key, function(stored, info)
                seen.dropped = false
                local record = if stored ~= nil then readRecord(foldClock(stored, info)) else nil
                local meta = if record ~= nil then record.meta else nil
                local last = if meta ~= nil then meta.lastSession else nil
                if
                    record == nil
                    or meta == nil
                    or meta.erased ~= nil
                    or meta.owner.sessionId ~= nil
                    or meta.owner.epoch ~= session.epoch
                    or meta.owner.handoff ~= true
                    or last == nil
                    or last.session ~= session.sessionId
                then
                    return nil, nil, nil
                end
                local owner = table.clone(meta.owner)
                owner.handoff = nil
                meta.owner = owner
                -- Not an owner write (A20): a stamp copied from the stored value is not this write's.
                local written = meta.written
                if written ~= nil then
                    local stamp = table.clone(written)
                    stamp.owner = false
                    meta.written = stamp
                end
                seen.dropped = true
                local userIds, metadata = carryKeyInfo(info, session.userId)
                return writeRecord(record), userIds, metadata
            end)
            return true
        end
    )
    if answer.status == "returned" then
        if seen.dropped then
            services.report.count("teleport.markDropped", 1)
        end
        return
    end
    services.report.count("teleport.markKept", 1)
    services.report.warn(
        `the mark of a teleport that sent nobody stayed in {session.name.key}: the next join keeps the data once`
    )
end

return dropHandoff
