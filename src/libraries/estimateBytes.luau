-- The size of a storable value once encoded as JSON, in bytes, computed with no service: what
-- measureBytes falls back to when it is given no JSON encoder (a memory world). In Roblox the
-- size comes from HttpService:JSONEncode itself. Call it on a storable value.
--
-- It is the length of standard JSON, as the bench's emulation of JSONEncode writes it: a quote or a
-- backslash counts one more byte for its escape, a backspace, form feed, newline, carriage return
-- or tab one more (`\n`), any other control character below 32 five more (`\u0001`, a NUL byte
-- `\u0000`), a slash and any non-ASCII character as they are. Run gh-46517916898-1 measured the
-- same lengths from HttpService:JSONEncode for a quote, a backslash, a slash, a newline, a tab,
-- the byte 01, a NUL byte, an e acute and an emoji (docs/requirements.md, section 0). A number
-- counts 17 significant digits, or more where the bench's encoder writes more (numberBytes, and
-- LibraryFormat), never less than that encoder. A buffer counts as its bytes in
-- base64 (LibraryFormat), plus one byte when JSONEncode could compress it: the `zbase64` key is
-- one byte longer, and a frame written only when it is 2 bytes shorter takes no more base64. So a
-- value never measures more in Roblox than estimated here, as far as the run of docs/values.md
-- measured JSONEncode.
--
-- `known`, when given, keeps the size of each table frozen whole (`deepFrozen`) it measured
-- (design 19.4, `checkSlice`): such a table cannot change, so its size is taken from there the
-- next time, and a value that shares most of its tables with the last one costs only its new
-- tables. The caller gives it only
-- tables already found storable.
local LibraryFormat = require("./LibraryFormat")
local asTable = require("./asTable")
local deepFrozen = require("./deepFrozen")

local BUFFER_OVERHEAD = #LibraryFormat.BUFFER_JSON_PREFIX + #LibraryFormat.BUFFER_JSON_SUFFIX

local function stringBytes(text: string): number
    local _, escaped = string.gsub(text, '["\\]', "")
    local _, controls = string.gsub(text, "%c", "")
    local _, short = string.gsub(text, "[\b\f\n\r\t]", "")
    local _, deletes = string.gsub(text, "\127", "")
    return #text + 2 + escaped + short + 5 * (controls - short - deletes)
end

local function numberBytes(number: number): number
    if number == 0 and 1 / number < 0 then
        return #LibraryFormat.NEGATIVE_ZERO_JSON
    end
    local bytes = #string.format("%.17g", number)
    local size = math.abs(number)
    if number % 1 == 0 and size < LibraryFormat.INTEGER_DIGITS_BELOW then
        -- An integer may be written with all its digits: 1e17 as 100000000000000000.
        return math.max(bytes, #string.format("%.0f", number))
    elseif size >= LibraryFormat.FIXED_SMALL_FROM and size < LibraryFormat.FIXED_SMALL_BELOW then
        -- Written 0.0000152587890625 where %g writes 1.52587890625e-05: one byte more.
        return bytes + 1
    end
    return bytes
end

local function estimateBytes(value: unknown, known: { [unknown]: number }?): number
    local fields = asTable(value)
    if fields ~= nil then
        local size = if known ~= nil then known[fields] else nil
        if size ~= nil then
            return size
        end
        local bytes, count = 2, 0
        local isArray = #fields > 0
        for key, item in fields do
            count += 1
            bytes += estimateBytes(item, known)
            if not isArray and type(key) == "string" then
                bytes += stringBytes(key) + 1
            end
        end
        bytes += math.max(count - 1, 0)
        if known ~= nil and deepFrozen[fields] then
            known[fields] = bytes
        end
        return bytes
    elseif type(value) == "string" then
        return stringBytes(value)
    elseif type(value) == "number" then
        return numberBytes(value)
    elseif type(value) == "boolean" then
        return if value then 4 else 5
    elseif type(value) == "buffer" then
        local length = buffer.len(value)
        local compressible = if length >= LibraryFormat.BUFFER_SHORTEST_COMPRESSED then 1 else 0
        return BUFFER_OVERHEAD + 4 * math.ceil(length / 3) + compressible
    end
    return 4
end

return estimateBytes
