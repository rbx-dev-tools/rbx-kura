-- The serializer of an array whose items all go through one serializer. Stored as an array of the stored
-- items. Encode and decode refuse a table that is not a plain array, and an error of an item names
-- its position.
local SerializerTypes = require("./SerializerTypes")
local arrayLength = require("./arrayLength")
local asTable = require("../../libraries/asTable")
local withPath = require("./withPath")

local function arraySerializer<T>(item: SerializerTypes.Serializer<T>): SerializerTypes.Serializer<{ T }>
    return {
        serialize = function(value: { T }): unknown
            local items = asTable(value)
            if items == nil then
                error(`expected an array, got a {typeof(value)}`, 0)
            end
            local stored: { unknown } = {}
            for position = 1, arrayLength(items, "an array") do
                stored[position] = withPath(`[{position}]`, item.serialize, value[position])
            end
            return stored
        end,
        deserialize = function(stored: unknown): { T }
            local items = asTable(stored)
            if items == nil then
                error(`a stored array: expected a table, got a {type(stored)}`, 0)
            end
            local value: { T } = {}
            for position = 1, arrayLength(items, "a stored array") do
                value[position] = withPath(`[{position}]`, item.deserialize, items[position])
            end
            return value
        end,
    }
end

return arraySerializer
