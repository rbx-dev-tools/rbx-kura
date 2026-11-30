-- The codec of a map with string keys whose values all go through one codec. Stored as a table of
-- the same keys and the stored values. Encode and decode refuse a key that is not a string, and an
-- error of a value names its key.
local CodecTypes = require("./CodecTypes")
local asTable = require("../../libraries/asTable")
local withPath = require("./withPath")

local function mapCodec<T>(item: CodecTypes.Codec<T>): CodecTypes.Codec<{ [string]: T }>
    return {
        encode = function(value: { [string]: T }): unknown
            if asTable(value) == nil then
                error(`expected a map, got a {typeof(value)}`, 0)
            end
            local stored: { [string]: unknown } = {}
            for key, entry in value do
                if type(key) ~= "string" then
                    error(`a map: the key {tostring(key)} is not a string`, 0)
                end
                stored[key] = withPath(key, item.encode, entry)
            end
            return stored
        end,
        decode = function(stored: unknown): { [string]: T }
            local entries = asTable(stored)
            if entries == nil then
                error(`a stored map: expected a table, got a {type(stored)}`, 0)
            end
            local value: { [string]: T } = {}
            for key, entry in entries do
                if type(key) ~= "string" then
                    error(`a stored map: the key {tostring(key)} is not a string`, 0)
                end
                value[key] = withPath(key, item.decode, entry)
            end
            return value
        end,
    }
end

return mapCodec
