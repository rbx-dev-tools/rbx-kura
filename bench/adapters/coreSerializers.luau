-- The serializer list of the game's slice on the core (requirement S4), of which a build declares the
-- first `build.serializers` entries (`declareCoreSlice`). The checker decodes a stored slice through the
-- entry its record names (`readCoreStored`), so the invariants read the game's data whatever pair
-- it was written in.
--
-- 1. The slice as it is.
-- 2. The unique items as a sorted list of their ids instead of a set: another stored shape for the
--    same value, which a build that knows only entry 1 cannot read (the scenario `twoStepRollout`).
--    Every other field, unknown ones included (S1), is kept as it is.
local KuraTypes = require("../../src/KuraTypes")
local asTable = require("../../src/libraries/asTable")

local asItIs: KuraTypes.AnySerializer = {
    serialize = function(value: unknown): unknown
        return value
    end,
    deserialize = function(stored: unknown): unknown
        return stored
    end,
}

local itemList: KuraTypes.AnySerializer = {
    serialize = function(value: unknown): unknown
        local fields = asTable(value)
        local items = if fields then asTable(fields.items) else nil
        if fields == nil or items == nil then
            return value
        end
        local ids: { string } = {}
        for id in items do
            table.insert(ids, tostring(id))
        end
        table.sort(ids)
        local encoded = table.clone(fields)
        encoded.items = ids
        return encoded
    end,
    deserialize = function(stored: unknown): unknown
        local fields = asTable(stored)
        local ids = if fields then asTable(fields.items) else nil
        if fields == nil or ids == nil then
            return stored
        end
        local items: { [string]: boolean } = {}
        for _, id in ids do
            items[tostring(id)] = true
        end
        local decoded = table.clone(fields)
        decoded.items = items
        return decoded
    end,
}

local coreSerializers: { KuraTypes.AnySerializer } = { asItIs, itemList }

return table.freeze(coreSerializers)
