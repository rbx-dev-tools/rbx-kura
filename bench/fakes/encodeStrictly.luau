-- The plain, reference form of `stableEncode`: what the bench's text of a value is. `stableEncode`
-- gives the same bytes faster, and hands this function every value it would refuse, so a refusal
-- raises exactly the error written here; `stableEncode.spec.luau` compares the two.
--
-- A value as text, with table keys sorted, so the same value always gives the same bytes. It is the
-- bench's own stand-in for the JSON a data store keeps: two values are equal when their texts
-- are. The stored size is measured by `storedSize`, on the form the service writes.
--
-- It throws on everything a real data store refuses or silently changes, so that a library cannot
-- pass the bench with data it would lose in production: a number that is not finite, a function or
-- other non-data value, a table that is neither a pure array nor a pure string-keyed dictionary
-- (mixed keys, an array with holes, non-string keys), a table that contains itself, and a string
-- that is not valid UTF-8 (the real service answers "Data stores can only accept valid UTF-8
-- characters").
--
-- A buffer is written as the service writes it: an object around its bytes in base64, so two
-- buffers are equal when their bytes are.
local DataStoreFormat = require("./DataStoreFormat")
local asTable = require("../../src/libraries/asTable")
local encodeBase64 = require("./encodeBase64")

local write: (value: unknown, out: { string }, open: { [unknown]: boolean }) -> ()

local function writeTable(fields: { [unknown]: unknown }, out: { string }, open: { [unknown]: boolean })
    if open[fields] then
        error("cannot store a table that contains itself", 0)
    end
    open[fields] = true
    local length = #fields
    local count = 0
    local names: { string } = {}
    for key in fields do
        count += 1
        if typeof(key) == "string" then
            if utf8.len(key) == nil then
                error("cannot store a key that is not valid UTF-8", 0)
            end
            table.insert(names, key)
        elseif typeof(key) ~= "number" then
            error("cannot store a table indexed by a " .. typeof(key), 0)
        elseif key % 1 ~= 0 or key < 1 or key > length then
            error("cannot store an array with holes or with keys that are not positions", 0)
        end
    end
    if #names > 0 and #names ~= count then
        error("cannot store a table that mixes array positions and string keys", 0)
    end
    if #names == 0 and count ~= length then
        error("cannot store an array with holes", 0)
    end
    if #names > 0 then
        table.sort(names)
        table.insert(out, "{")
        for index, name in names do
            table.insert(out, if index > 1 then "," else "")
            table.insert(out, string.format("%q:", name))
            write(fields[name], out, open)
        end
        table.insert(out, "}")
    else
        table.insert(out, "[")
        for index = 1, length do
            table.insert(out, if index > 1 then "," else "")
            write(fields[index], out, open)
        end
        table.insert(out, "]")
    end
    open[fields] = nil
end

function write(value: unknown, out: { string }, open: { [unknown]: boolean })
    local fields = asTable(value)
    if value == nil then
        table.insert(out, "null")
    elseif typeof(value) == "boolean" then
        table.insert(out, if value then "true" else "false")
    elseif typeof(value) == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("cannot store a number that is not finite", 0)
        end
        table.insert(out, string.format("%.17g", value))
    elseif typeof(value) == "string" then
        if utf8.len(value) == nil then
            error("cannot store a string that is not valid UTF-8", 0)
        end
        table.insert(out, string.format("%q", value))
    elseif type(value) == "buffer" then
        table.insert(
            out,
            DataStoreFormat.BUFFER_JSON_PREFIX .. encodeBase64(value) .. DataStoreFormat.BUFFER_JSON_SUFFIX
        )
    elseif fields ~= nil then
        writeTable(fields, out, open)
    else
        error("cannot store a " .. typeof(value), 0)
    end
end

local function encodeStrictly(value: unknown): string
    local out: { string } = {}
    write(value, out, {})
    return table.concat(out)
end

return encodeStrictly
