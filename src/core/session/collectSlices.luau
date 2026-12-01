-- Runs the `beforeSave` collectors of every slice when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, if the slice accepts it. A collector that
-- throws or yields (A12), or a value the slice refuses, leaves the slice as it was and is
-- reported: one feature must not stop the save of the others. A collected value is logged whole
-- for the replay check: a collector exists to bring in state from outside, so it is not run again.
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local callGame = require("../../libraries/callGame")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local logReplay = require("../store/logReplay")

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

local function collectSlices(context: SessionTypes.Context, session: SessionTypes.Session)
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if collectors ~= nil then
            local entry = context.slices.slices[key]
            for _, collector in table.clone(collectors) do
                local caught = callGame(context.detectYields, collect, collector, entry, session.id, session.data[key])
                if not caught.ok then
                    local how = if caught.failure.kind == "Yielded" then "yielded" else "raised"
                    context.raise(`beforeSave of slice "{key}" {how}: {caught.failure.traceback}`)
                else
                    local collected = caught.value
                    if collected.refusal ~= nil then
                        context.services.report.count("collect.refused", 1)
                        context.services.report.warn(
                            `beforeSave of slice "{key}" refused ({collected.refusal}): {collected.detail or ""}`
                        )
                    elseif collected.value ~= nil then
                        -- A change like any other: the unlocked mode writes it (C3).
                        session.changed[key] = session.revision
                        session.data[key] = collected.value
                        logReplay(context, session, { kind = "set", slice = key, after = collected.value })
                    end
                end
            end
        end
    end
end

return collectSlices
