-- A value as text, with table keys sorted, so the same value always gives the same bytes: the
-- bench's own stand-in for the JSON a data store keeps. Two values are equal when their texts are;
-- the stored size is measured by `storedSize`, on the form the service writes. What the text is, and every value a data store refuses or
-- silently changes, is written once, in `encodeStrictly`.
--
-- This is the fast path of the same function, for the values a data store keeps: it gives the
-- bytes of `encodeStrictly` without its checks on every key and every number. The text of a
-- string and of a number is remembered (a pure function of its input, so the memory changes no
-- output), and a value the fast path would have to refuse is handed whole to `encodeStrictly`,
-- which raises the error it always raised. The profile of the bench found a third to two thirds of
-- a run spent here before. `stableEncode.spec.luau` compares the two functions. A buffer is
-- written as `encodeStrictly` writes it: the object around its bytes in base64 the service keeps.
local DataStoreFormat = require("./DataStoreFormat")
local asTable = require("../../src/libraries/asTable")
local encodeBase64 = require("./encodeBase64")
local encodeStrictly = require("./encodeStrictly")

local quoted: { [string]: string } = {}
local numbers: { [number]: string } = {}
local entries, bytes = 0, 0

-- Counts one more text remembered, of `size` bytes, and forgets everything past the budget.
local function remember(size: number)
    entries += 1
    bytes += size
    if entries > DataStoreFormat.ENCODE_MEMORY_ENTRIES or bytes > DataStoreFormat.ENCODE_MEMORY_BYTES then
        table.clear(quoted)
        table.clear(numbers)
        entries, bytes = 1, size
    end
end

-- `%q` as Luau writes it, or nil for a string that is not valid UTF-8. A long string is
-- remembered too: Luau strings are interned, so finding it again costs a lookup, not a reading.
local function quote(text: string): string?
    local known = quoted[text]
    if known ~= nil then
        return known
    end
    if utf8.len(text) == nil then
        return nil
    end
    local written = string.format("%q", text)
    if #written <= DataStoreFormat.ENCODE_MEMORY_BYTES // 4 then
        remember(#written)
        quoted[text] = written
    end
    return written
end
-- `%.17g`, or nil for a number that is not finite. Zero is apart: 0 and -0 are one table key but
-- two texts.
local function number(value: number): string?
    if value ~= value or value == math.huge or value == -math.huge then
        return nil
    end
    if value == 0 then
        return if 1 / value < 0 then "-0" else "0"
    end
    local known = numbers[value]
    if known ~= nil then
        return known
    end
    local written = string.format("%.17g", value)
    remember(#written)
    numbers[value] = written
    return written
end

-- Appends the text of `value` to `out` and returns true, or returns false at the first thing a
-- data store would refuse, leaving `out` unfinished.
local write: (value: unknown, out: { string }, open: { [unknown]: boolean }) -> boolean

local function writeTable(fields: { [unknown]: unknown }, out: { string }, open: { [unknown]: boolean }): boolean
    if open[fields] then
        return false
    end
    open[fields] = true
    local length = #fields
    local count = 0
    local names: { string } = {}
    for key in fields do
        count += 1
        if type(key) == "string" then
            names[#names + 1] = key
        elseif type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            return false
        end
    end
    if #names > 0 then
        if #names ~= count then
            return false
        end
        table.sort(names)
        out[#out + 1] = "{"
        for index, name in names do
            local key = quote(name)
            if key == nil then
                return false
            end
            out[#out + 1] = if index > 1 then "," .. key .. ":" else key .. ":"
            if not write(fields[name], out, open) then
                return false
            end
        end
        out[#out + 1] = "}"
    else
        if count ~= length then
            return false
        end
        out[#out + 1] = "["
        for index = 1, length do
            if index > 1 then
                out[#out + 1] = ","
            end
            if not write(fields[index], out, open) then
                return false
            end
        end
        out[#out + 1] = "]"
    end
    open[fields] = nil
    return true
end

-- Appends a text to the output, or says that there is none: a scalar the fast path refuses.
local function push(out: { string }, text: string?): boolean
    if text == nil then
        return false
    end
    table.insert(out, text)
    return true
end

function write(value: unknown, out: { string }, open: { [unknown]: boolean }): boolean
    if value == nil then
        return push(out, "null")
    elseif value == true then
        return push(out, "true")
    elseif value == false then
        return push(out, "false")
    elseif type(value) == "number" then
        return push(out, number(value))
    elseif type(value) == "string" then
        return push(out, quote(value))
    elseif type(value) == "buffer" then
        return push(
            out,
            DataStoreFormat.BUFFER_JSON_PREFIX .. encodeBase64(value) .. DataStoreFormat.BUFFER_JSON_SUFFIX
        )
    end
    local fields = asTable(value)
    return fields ~= nil and writeTable(fields, out, open)
end

local function stableEncode(value: unknown): string
    local out: { string } = {}
    if write(value, out, {}) then
        return table.concat(out)
    end
    return encodeStrictly(value)
end

return stableEncode
