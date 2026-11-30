-- The codec of the items of one enum, stored by name. A game passes the items of the enum, as in
-- `enumCodec(Enum.Material:GetEnumItems())`, and gets a `Codec<Enum.Material>`. Encode refuses an
-- item of another enum; decode refuses a name the enum does not have (an item Roblox removed).
local CodecTypes = require("./CodecTypes")
local readField = require("./readField")

local function enumCodec<V>(items: { V }): CodecTypes.Codec<V>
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
            local item = if type(stored) == "string" then byName[stored] else nil
            if item == nil then
                error(`a stored enum item: {tostring(stored)} is not the name of an item of the enum`, 0)
            end
            return item
        end,
    }
end

return enumCodec
