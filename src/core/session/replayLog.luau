-- Runs the replay log of a session again (requirement A11, design 20.2): every logged write, in
-- order, on the slices as last saved, each in the writing mode it ran in, and compares each new
-- value with the one the write left in memory. Returns nil, or what the first entry that differs
-- did, and where its value differs. Then every slice with the check on must be, in memory, the
-- value its last write left: anything else was changed outside the library's writes.
--
-- It catches what one double run cannot: a function that read state that changed between the
-- call and the save, an argument changed after the call (a buffer written in place), a value
-- maintained by game code outside the library. Game code: the caller runs it through `callGame`.
local OperationTypes = require("../operations/OperationTypes")
local SessionTypes = require("./SessionTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local findDifference = require("../../libraries/findDifference")
local runWrite = require("../operations/runWrite")

local function replayLog(
    context: SessionTypes.Context,
    replay: SessionTypes.Replay,
    data: { [string]: unknown }
): string?
    local clock = context.services.clocks.clock
    local working: { [string]: unknown } = {}
    for index, entry in replay.entries do
        local key = entry.slice
        local current = working[key]
        if current == nil then
            current = replay.base[key]
        end
        local replayed: unknown
        local label: string
        if entry.kind == "operation" then
            label = `the operation "{entry.name}"`
            local settings: OperationTypes.WriteSettings = { writes = entry.writes, doubleRun = false, clock = clock }
            replayed = runWrite(settings, entry.run, current, entry.args).new
        elseif entry.kind == "edit" then
            label = "an update"
            local edit = entry.edit
            local settings: OperationTypes.WriteSettings = { writes = entry.writes, doubleRun = false, clock = clock }
            replayed = runWrite(settings, function(value: unknown, _: unknown): (unknown, unknown)
                return edit(value), nil
            end, current, nil).new
        elseif entry.kind == "set" then
            label = "a value collected by beforeSave"
            replayed = entry.after
        else
            return exhaustiveMatch(entry.kind)
        end
        if replayed == nil then
            replayed = current
        end
        local path = findDifference(replayed, entry.after)
        if path ~= nil then
            return `the replay check: write {index} since the last save, {label} on slice "{key}", `
                .. `gives another value at {path} than when it was applied (A11)`
        end
        working[key] = entry.after
    end
    for key, entry in context.slices.slices do
        if entry.replayCheck then
            local last = working[key]
            if last == nil then
                last = replay.base[key]
            end
            local path = if rawequal(last, data[key]) then nil else findDifference(last, data[key])
            if path ~= nil then
                return `the replay check: slice "{key}" was changed outside the library's writes, at {path} (A11)`
            end
        end
    end
    return nil
end

return replayLog
