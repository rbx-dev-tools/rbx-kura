-- Runs the `beforeSave` collectors of every slice when a save takes its snapshot (requirement
-- A5): what a collector returns replaces the slice, if the slice accepts it. A collector that
-- throws, or a value the slice refuses, leaves the slice as it was and is reported: one feature
-- must not stop the save of the others.
--
-- A slice a plug-in reserves is not collected (`changeRefusal`): its collectors are not called for
-- this save, so what they hold stays with them for the next one. A reservation that lasts until
-- the save that releases costs that slice what its collectors still held.
local SessionTypes = require("./SessionTypes")
local changeRefusal = require("./changeRefusal")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")

local function collectSlices(context: SessionTypes.Context, session: SessionTypes.Session)
    for _, key in context.slices.order do
        local collectors = context.collectors[key]
        if collectors ~= nil and changeRefusal(context, session, key) ~= nil then
            context.services.report.count("collect.reserved", 1)
        elseif collectors ~= nil then
            for _, collect in table.clone(collectors) do
                local ok, collected = pcall(collect, session.id, session.data[key])
                if not ok then
                    context.raise(`beforeSave of slice "{key}": {tostring(collected)}`)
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
    end
end

return collectSlices
