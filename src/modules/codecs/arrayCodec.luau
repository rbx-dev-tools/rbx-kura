-- The codec of an array whose items all go through one codec. Stored as an array of the stored
-- items. Encode and decode refuse a table that is not a plain array, and an error of an item names
-- its position.
local CodecTypes = require("./CodecTypes")
local arrayLength = require("./arrayLength")
local asTable = require("../../libraries/asTable")
local withPath = require("./withPath")

local function arrayCodec<T>(item: CodecTypes.Codec<T>): CodecTypes.Codec<{ T }>
    return {
        encode = function(value: { T }): unknown
            local items = asTable(value)
            if items == nil then
                error(`expected an array, got a {typeof(value)}`, 0)
            end
            local stored: { unknown } = {}
            for position = 1, arrayLength(items, "an array") do
                stored[position] = withPath(`[{position}]`, item.encode, value[position])
            end
            return stored
        end,
        decode = function(stored: unknown): { T }
            local items = asTable(stored)
            if items == nil then
                error(`a stored array: expected a table, got a {type(stored)}`, 0)
            end
            local value: { T } = {}
            for position = 1, arrayLength(items, "a stored array") do
                value[position] = withPath(`[{position}]`, item.decode, items[position])
            end
            return value
        end,
    }
end

return arrayCodec
