-- Runs the `beforeSave` collectors of the slices when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, as a plain update would (A27), and the
-- listeners of `changed` are told. The value goes through exactly the checks of `slice.update`:
-- the slice's validator, its stored form and its size, the game's `allow` hooks asked about an
-- update of the slice, and its valuables, so a value that lowers an amount or drops a unique item
-- is refused with `strictUpdates` (Studio and tests) and elsewhere kept, counted and reported
-- (`reportLowered`). A refused value leaves the slice as it was, the save goes on, and the
-- refusal is reported: a warning, the signal `beforeSaveRefused` and an event of the log. A
-- collector that throws or yields (A12) is reported the same way: one feature must not stop the
-- save of the others. A collected value is logged whole for the replay check: a collector exists
-- to bring in state from outside, so it is not run again.
--
-- A slice a plug-in reserves is not collected (`changeRefusal`): its collectors are not called for
-- this save, so what they hold stays with them for the next one. Returns the keys of the slices
-- skipped so, in the order of the registry: the save that releases keeps them, because nothing
-- calls their collectors after it (`saveSession`).
--
-- `only` limits the pass to those slices: the later tries of a release collect what an earlier
-- try had to skip, and never call a collector twice for one release.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local callGame = require("../../libraries/callGame")
local changeRefusal = require("./changeRefusal")
local checkCollected = require("./checkCollected")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local failureVerb = require("../../libraries/failureVerb")
local findLowered = require("../slices/findLowered")
local logReplay = require("../store/logReplay")
local refuseCollected = require("./refuseCollected")
local tellChanged = require("../store/tellChanged")

type Collected = { value: unknown, refusal: SliceTypes.CheckRefusal?, detail: string?, lowered: string? }

local function collect(
    collector: SessionTypes.Collector,
    entry: SliceTypes.Entry,
    id: SessionTypes.Id,
    value: unknown
): Collected
    local collected = collector(id, value)
    if collected == nil or collected == value then
        return { value = nil, refusal = nil, detail = nil, lowered = nil }
    end
    if entry.freezeValues then
        deepFreeze(collected)
    end
    local refusal: SliceTypes.CheckRefusal?, detail = checkSlice(entry, collected)
    -- The valuables are game code: measured here, inside the yield check (A12).
    local lowered = if refusal == nil then findLowered(entry, value, collected) else nil
    return { value = collected, refusal = refusal, detail = detail, lowered = lowered }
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
                refuseCollected(context, session, key, failure.kind, nil)
            else
                local refusal: KuraTypes.Reason? = collected.refusal
                local detail = collected.detail
                local value = collected.value
                if refusal == nil and value ~= nil then
                    refusal, detail = checkCollected(context, session, key, value, collected.lowered)
                end
                if refusal ~= nil then
                    refuseCollected(context, session, key, refusal, detail)
                elseif value ~= nil then
                    -- A change like any other: the unlocked mode writes it (C3), and the listeners
                    -- of `changed` are told, with no operation (A5, A27).
                    local old = session.data[key]
                    session.changed[key] = session.revision
                    session.data[key] = value
                    logReplay(context, session, { kind = "set", slice = key, after = value })
                    tellChanged(context, session, key, value, old, nil, nil)
                end
            end
        end
    end
    return skipped
end

return collectSlices
