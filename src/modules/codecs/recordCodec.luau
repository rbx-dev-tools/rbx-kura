-- The codec of a record: the fields named in `fields` go through their codec, every other field is
-- kept as it is (values are immutable in this library, so a field kept is not copied), and a field
-- that is missing stays missing. An error of a field names it.
--
-- `shape` is the default of the record (the slice's default, or one item of a list), used for its
-- type: the codec is a `Codec<T>` of that type, so a slice declared with it, and a list or a map of
-- it, stay typed with no annotation, under both solvers:
--
--     local homeCodec = recordCodec(DEFAULT_HOME, { spawn = robloxCodecs.cframe(CFrame.new) })
--     playerData.slice({ key = "home", default = DEFAULT_HOME, codec = homeCodec })
--
-- Luau cannot compute the type of the record from the codecs of its fields without type functions,
-- which this library does not use, so nothing checks that the codec of a field matches the type of
-- that field in the record: the round-trip spec of the game's codec does.
local CodecTypes = require("./CodecTypes")
local asTable = require("../../libraries/asTable")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local withPath = require("./withPath")

local function convert(
    value: unknown,
    fields: { [string]: CodecTypes.AnyCodec },
    direction: "encode" | "decode",
    what: string
): { [unknown]: unknown }
    local source = asTable(value)
    if source == nil then
        error(`{what}: expected a table, got a {typeof(value)}`, 0)
    end
    local result: { [unknown]: unknown } = {}
    for key, field in source do
        local codec = if type(key) == "string" then fields[key] else nil
        if codec ~= nil and type(key) == "string" then
            local step: (unknown) -> unknown
            if direction == "encode" then
                step = codec.encode
            elseif direction == "decode" then
                step = codec.decode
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

local function recordCodec<T>(shape: T, fields: { [string]: CodecTypes.AnyCodec }): CodecTypes.Codec<T>
    if asTable(shape) == nil then
        error(`a record codec takes the default of its record as its shape, got a {typeof(shape)}`, 2)
    end
    return {
        encode = function(value: T): unknown
            return convert(value, fields, "encode", "a record")
        end,
        decode = function(stored: unknown): T
            -- A record made field by field from the stored one: of the shape's type as far as the
            -- codec of each field matches that field, which the game's round-trip spec checks.
            local record: unknown = convert(stored, fields, "decode", "a stored record")
            return record :: T
        end,
    }
end

return recordCodec
