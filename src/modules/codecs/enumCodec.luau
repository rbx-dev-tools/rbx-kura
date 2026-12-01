-- The codec of the items of one enum, stored by name. A game passes the items of the enum, as in
-- `enumCodec(Enum.Material:GetEnumItems())`, and gets a `Codec<Enum.Material>`. Encode refuses an
-- item of another enum. Decode refuses a stored value that is not a string.
--
-- A stored name the enum does not have is an item Roblox removed or renamed since the save. With
-- no `fallback` decode refuses it, and the whole profile then fails to load as Corrupt until the
-- game ships a migration. With a `fallback` (one of the items) it decodes as that item, the
-- profile loads, and the next save stores the fallback's name in place of the old one:
--
--     codecs.enum(Enum.Material:GetEnumItems(), Enum.Material.Plastic)
--
-- Give a fallback to an enum whose items come and go (materials, fonts) where any item will do;
-- leave it out where a wrong item would be worse than a refused load.
local CodecTypes = require("./CodecTypes")
local readField = require("./readField")

local function enumCodec<V>(items: { V }, fallback: V?): CodecTypes.Codec<V>
    local byName: { [string]: V } = {}
    for _, item in items do
        local name = readField(item, "Name")
        if type(name) ~= "string" then
            error("an enum codec takes the items of one enum, as GetEnumItems() returns them", 0)
        end
        byName[name] = item
    end
    if next(byName) == nil then
        error("an enum codec needs at least one item", 0)
    end
    if fallback ~= nil and table.find(items, fallback) == nil then
        error(`the fallback of an enum codec must be one of its items, got {tostring(fallback)}`, 0)
    end
    return {
        encode = function(value: V): unknown
            local name = readField(value, "Name")
            local item = if type(name) == "string" then byName[name] else nil
            if item == nil or item ~= value then
                error(`expected an item of the enum, got {tostring(value)}`, 0)
            end
            return name
        end,
        decode = function(stored: unknown): V
            if type(stored) ~= "string" then
                error(`a stored enum item: expected a name, got a {typeof(stored)}`, 0)
            end
            local item = byName[stored] or fallback
            if item == nil then
                error(`a stored enum item: {stored} is not the name of an item of the enum`, 0)
            end
            return item
        end,
    }
end

return enumCodec
