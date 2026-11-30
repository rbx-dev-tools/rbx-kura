-- The `taskEnd` measurement: what became of a record a task left held when it ended, from the
-- key as its holder saw it last and as another server read it a while later. It tells what the
-- end of a Luau execution task does to its server, and is never a verdict.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")

local function labelled(events: { CoreRunTypes.Event }, label: string): CoreRunTypes.Event?
    for _, snapshot in pickEvents(events, CoreRunFormat.TASK_END, nil, "snapshot", nil) do
        if snapshot.fields.label == label and snapshot.fields.readable == true then
            return snapshot
        end
    end
    return nil
end

local function readTaskEnd(events: { CoreRunTypes.Event }): string
    local held, later = labelled(events, "held"), labelled(events, "later")
    if held == nil or later == nil then
        return "not measured: the record was not read on both sides of the end of the task"
    end
    local seconds = string.format("%.0f", (later.at - held.at) / 1000)
    local before, after = numberOf(held.fields, "renewCount") or 0, numberOf(later.fields, "renewCount") or 0
    if later.fields.owner == nil then
        return `released within {seconds} s: the server ran its shutdown when its task ended, and the core released`
    elseif later.fields.owner ~= held.fields.owner then
        return `held by another session {seconds} s later: not what this measurement expects`
    elseif after > before then
        return `renewed {after - before} time(s) in {seconds} s: the server lived on after its task, and the core kept its lease`
    end
    return `left as it was for {seconds} s: the server stopped with its task, or its threads did, without a release`
end

return readTaskEnd
