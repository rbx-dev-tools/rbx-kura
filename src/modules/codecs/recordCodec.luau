-- The codec of a record: the fields named in `fields` go through their codec, every other field is
-- kept as it is (values are immutable in this library, so a field kept is not copied), and a field
-- that is missing stays missing. An error of a field names it.
--
-- Luau cannot compute the type of the record from the codecs of its fields without type functions,
-- which this library does not use, and the new solver does not infer a type parameter that only
-- appears in a result from the annotation of the variable. So the result is `Codec<any>` and the
-- game states the record type by annotation, which both solvers then hold it to:
--
--     local homeCodec: Codec<Home> = recordCodec({ spawn = cframeCodec(CFrame.new) })
--
-- Nothing checks that the codec of a field matches the type of that field in the record: the
-- round-trip spec of the game's codec does.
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

local function recordCodec(fields: { [string]: CodecTypes.AnyCodec }): CodecTypes.AnyCodec
    return {
        encode = function(value: any): unknown
            return convert(value, fields, "encode", "a record")
        end,
        decode = function(stored: unknown): any
            return convert(stored, fields, "decode", "a stored record")
        end,
    }
end

return recordCodec
