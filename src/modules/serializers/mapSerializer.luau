-- The serializer of a map with string keys whose values all go through one serializer. Stored as a table of
-- the same keys and the stored values. Encode and decode refuse a key that is not a string, and an
-- error of a value names its key.
local SerializerTypes = require("./SerializerTypes")
local asTable = require("../../libraries/asTable")
local withPath = require("./withPath")

local function mapSerializer<T>(item: SerializerTypes.Serializer<T>): SerializerTypes.Serializer<{ [string]: T }>
    return {
        serialize = function(value: { [string]: T }): unknown
            if asTable(value) == nil then
                error(`expected a map, got a {typeof(value)}`, 0)
            end
            local stored: { [string]: unknown } = {}
            for key, entry in value do
                if type(key) ~= "string" then
                    error(`a map: the key {tostring(key)} is not a string`, 0)
                end
                stored[key] = withPath(key, item.serialize, entry)
            end
            return stored
        end,
        deserialize = function(stored: unknown): { [string]: T }
            local entries = asTable(stored)
            if entries == nil then
                error(`a stored map: expected a table, got a {type(stored)}`, 0)
            end
            local value: { [string]: T } = {}
            for key, entry in entries do
                if type(key) ~= "string" then
                    error(`a stored map: the key {tostring(key)} is not a string`, 0)
                end
                value[key] = withPath(key, item.deserialize, entry)
            end
            return value
        end,
    }
end

return mapSerializer
