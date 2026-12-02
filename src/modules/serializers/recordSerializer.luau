-- The serializer of a record: the fields named in `fields` go through their serializer, every other field is
-- kept as it is (values are immutable in this library, so a field kept is not copied), and a field
-- that is missing stays missing. An error of a field names it.
--
-- `shape` is the default of the record (the slice's default, or one item of a list), used for its
-- type: the serializer is a `Serializer<T>` of that type, so a slice declared with it, and a list or a map of
-- it, stay typed with no annotation, under both solvers:
--
--     local homeSerializer = recordSerializer(DEFAULT_HOME, { spawn = robloxSerializers.cframe(CFrame.new) })
--     store.slice({ key = "home", default = DEFAULT_HOME, serializer = homeSerializer })
--
-- Luau cannot compute the type of the record from the serializers of its fields without type functions,
-- which this library does not use, so nothing checks that the serializer of a field matches the type of
-- that field in the record: the round-trip spec of the game's serializer does.
local SerializerTypes = require("./SerializerTypes")
local asTable = require("../../libraries/asTable")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local withPath = require("./withPath")

local function convert(
    value: unknown,
    fields: { [string]: SerializerTypes.AnySerializer },
    direction: "encode" | "decode",
    what: string
): { [unknown]: unknown }
    local source = asTable(value)
    if source == nil then
        error(`{what}: expected a table, got a {typeof(value)}`, 0)
    end
    local result: { [unknown]: unknown } = {}
    for key, field in source do
        local serializer = if type(key) == "string" then fields[key] else nil
        if serializer ~= nil and type(key) == "string" then
            local step: (unknown) -> unknown
            if direction == "encode" then
                step = serializer.serialize
            elseif direction == "decode" then
                step = serializer.deserialize
            else
                return exhaustiveMatch(direction)
            end
            result[key] = withPath(key, step, field)
        else
            result[key] = field
        end
    end
    return result
end

local function recordSerializer<T>(
    shape: T,
    fields: { [string]: SerializerTypes.AnySerializer }
): SerializerTypes.Serializer<T>
    if asTable(shape) == nil then
        error(`a record serializer takes the default of its record as its shape, got a {typeof(shape)}`, 2)
    end
    return {
        serialize = function(value: T): unknown
            return convert(value, fields, "encode", "a record")
        end,
        deserialize = function(stored: unknown): T
            -- A record made field by field from the stored one: of the shape's type as far as the
            -- serializer of each field matches that field, which the game's round-trip spec checks.
            local record: unknown = convert(stored, fields, "decode", "a stored record")
            return record :: T
        end,
    }
end

return recordSerializer
