-- Runs the `beforeSave` collectors of the slices when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, if the slice accepts it. A collector that
-- throws, or a value the slice refuses, leaves the slice as it was and is reported: one feature
-- must not stop the save of the others.
--
-- A slice a plug-in reserves is not collected (`changeRefusal`): its collectors are not called for
-- this save, so what they hold stays with them for the next one. Returns the keys of the slices
-- skipped so, in the order of the registry: the save that releases keeps them, because nothing
-- calls their collectors after it (`saveSession`).
--
-- `only` limits the pass to those slices: the later tries of a release collect what an earlier
-- try had to skip, and never call a collector twice for one release.
local SessionTypes = require("./SessionTypes")
local changeRefusal = require("./changeRefusal")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")

local function collectSlices(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    only: { string }?
): { string }
    local skipped: { string } = {}
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if collectors == nil or #collectors == 0 or (only ~= nil and table.find(only, key) == nil) then
            continue
        elseif changeRefusal(context, session, key, nil) ~= nil then
            context.services.report.count("collect.reserved", 1)
            table.insert(skipped, key)
            continue
        end
        for _, collect in table.clone(collectors) do
            local collected: unknown = nil
            local problem: string? = nil
            xpcall(function()
                collected = collect(session.id, session.data[key])
            end, function(raised: unknown)
                problem = debug.traceback(tostring(raised), 2)
            end)
            if problem ~= nil then
                context.raise(`beforeSave of slice "{key}": {problem}`)
            elseif collected ~= nil then
                local reason, detail = checkSlice(context.slices.slices[key], collected)
                if reason ~= nil then
                    context.services.report.count("collect.refused", 1)
                    context.services.report.warn(`beforeSave of slice "{key}" refused ({reason}): {detail or ""}`)
                else
                    if context.freezeValues then
                        deepFreeze(collected)
                    end
                    session.data[key] = collected
                end
            end
        end
    end
    return skipped
end

return collectSlices
