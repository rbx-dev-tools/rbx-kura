-- Runs the `beforeSave` collectors of every slice when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, if the slice accepts it. A collector that
-- throws, or a value the slice refuses, leaves the slice as it was and is reported: one feature
-- must not stop the save of the others.
local SessionTypes = require("./SessionTypes")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local safeCall = require("../../libraries/safeCall")

local function collectSlices(context: SessionTypes.Context, session: SessionTypes.Session)
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if collectors ~= nil then
            for _, collect in table.clone(collectors) do
                local caught = safeCall(collect, session.id, session.data[key])
                local collected = if caught.ok then caught.value else nil
                if not caught.ok then
                    context.raise(`beforeSave of slice "{key}": {caught.failure.traceback}`)
                elseif collected ~= nil then
                    local reason, detail = checkSlice(context.slices.slices[key], collected)
                    if reason ~= nil then
                        context.services.report.count("collect.refused", 1)
                        context.services.report.warn(`beforeSave of slice "{key}" refused ({reason}): {detail or ""}`)
                    else
                        if context.freezeValues then
                            deepFreeze(collected)
                        end
                        if collected ~= session.data[key] then
                            -- A change like any other: the unlocked mode writes it (C3).
                            session.changed[key] = session.revision
                        end
                        session.data[key] = collected
                    end
                end
            end
        end
    end
end

return collectSlices
