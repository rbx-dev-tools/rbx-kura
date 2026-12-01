-- Runs the `beforeSave` collectors of the slices when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, if the slice accepts it, and the listeners of
-- `changed` are told, as for a plain update (A27). A collector that throws or yields (A12), or a
-- value the slice refuses, leaves the slice as it was and is reported: one feature must not stop
-- the save of the others. A collected value is logged whole
-- for the replay check: a collector exists to bring in state from outside, so it is not run again.
--
-- A slice a plug-in reserves is not collected (`changeRefusal`): its collectors are not called for
-- this save, so what they hold stays with them for the next one. Returns the keys of the slices
-- skipped so, in the order of the registry: the save that releases keeps them, because nothing
-- calls their collectors after it (`saveSession`).
--
-- `only` limits the pass to those slices: the later tries of a release collect what an earlier
-- try had to skip, and never call a collector twice for one release.
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local callGame = require("../../libraries/callGame")
local changeRefusal = require("./changeRefusal")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local failureVerb = require("../../libraries/failureVerb")
local logReplay = require("../store/logReplay")
local recordRefusal = require("./recordRefusal")
local tellChanged = require("../store/tellChanged")

type Collected = { value: unknown, refusal: SliceTypes.CheckRefusal?, detail: string? }

local function collect(
    collector: SessionTypes.Collector,
    entry: SliceTypes.Entry,
    id: SessionTypes.Id,
    value: unknown
): Collected
    local collected = collector(id, value)
    if collected == nil or collected == value then
        return { value = nil, refusal = nil, detail = nil }
    end
    if entry.freezeValues then
        deepFreeze(collected)
    end
    local refusal: SliceTypes.CheckRefusal?, detail = checkSlice(entry, collected)
    return { value = collected, refusal = refusal, detail = detail }
end

local function collectSlices(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    only: { string }?
): { string }
    local skipped: { string } = {}
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if
            collectors == nil
            or #collectors == 0
            or (only ~= nil and table.find(only, key) == nil)
            -- A slice of another kind of record (N7): this record does not hold it.
            or session.data[key] == nil
        then
            continue
        elseif changeRefusal(context, session, key, nil) ~= nil then
            context.services.report.count("collect.reserved", 1)
            table.insert(skipped, key)
            continue
        end
        local entry = context.slices.slices[key]
        for _, collector in table.clone(collectors) do
            local failure, collected =
                callGame(context.detectYields, collect, collector, entry, session.id, session.data[key])
            if failure ~= nil then
                context.raise(`beforeSave of slice "{key}" {failureVerb(failure.kind)}: {failure.traceback}`)
            else
                local refusal: string? = collected.refusal
                local detail = collected.detail
                if refusal == nil and collected.value ~= nil then
                    refusal, detail = recordRefusal(context, session, key, collected.value, nil)
                end
                if refusal ~= nil then
                    context.services.report.count("collect.refused", 1)
                    context.services.report.warn(`beforeSave of slice "{key}" refused ({refusal}): {detail or ""}`)
                elseif collected.value ~= nil then
                    -- A change like any other: the unlocked mode writes it (C3), and the listeners
                    -- of `changed` are told, with no operation (A5, A27).
                    local old = session.data[key]
                    session.changed[key] = session.revision
                    session.data[key] = collected.value
                    logReplay(context, session, { kind = "set", slice = key, after = collected.value })
                    tellChanged(context, session, key, collected.value, old, nil, nil)
                end
            end
        end
    end
    return skipped
end

return collectSlices
