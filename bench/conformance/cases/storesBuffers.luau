-- A buffer is kept: it reads back with the same bytes, alone or inside a table, through SetAsync
-- and UpdateAsync, and each read is its own copy. Its stored size is the object a data store
-- writes for it, its bytes in base64 (DataStoreFormat.BUFFER_JSON_PREFIX): a buffer whose encoded
-- form is exactly the value limit is accepted, and one base64 quantum more is refused. The bytes
-- of the large ones are pseudo-random, so a service that compresses them cannot make them smaller.
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreFormat = require("../../fakes/DataStoreFormat")
local asTable = require("../../fakes/asTable")

local OVERHEAD = #DataStoreFormat.BUFFER_JSON_PREFIX + #DataStoreFormat.BUFFER_JSON_SUFFIX

-- `length` bytes from a fixed linear congruential generator: the same on every runtime.
local function noise(length: number): buffer
    local bytes = buffer.create(length)
    local state = 12345
    for index = 0, length - 1 do
        state = (state * 1103515245 + 12345) % 2147483648
        buffer.writeu8(bytes, index, state // 65536 % 256)
    end
    return bytes
end

local function bytesOf(value: unknown): string?
    return if type(value) == "buffer" then buffer.tostring(value) else nil
end

local case: ConformanceTypes.Case = {
    name = "a buffer is kept byte for byte and counts as its base64 form",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local small = buffer.create(256)
        for index = 0, 255 do
            buffer.writeu8(small, index, index)
        end
        local expected = buffer.tostring(small)

        local key = harness.key("buffersAlone")
        store:SetAsync(key, small)
        buffer.writeu8(small, 0, 99)
        local back = store:GetAsync(key)
        expect.equal(bytesOf(back), expected, "a buffer read back")
        if type(back) == "buffer" then
            buffer.writeu8(back, 1, 99)
        end
        expect.equal(bytesOf((store:GetAsync(key))), expected, "each read is its own copy")

        local nestedKey = harness.key("buffersNested")
        store:UpdateAsync(nestedKey, function()
            return { blob = noise(10), name = "blob" }, nil, nil
        end)
        local seen: string? = nil
        store:UpdateAsync(nestedKey, function(old: unknown)
            local fields = asTable(old)
            seen = if fields then bytesOf(fields.blob) else nil
            return old, nil, nil
        end)
        expect.equal(seen, buffer.tostring(noise(10)), "a buffer in a table, seen by a transform")
        local nested = asTable((store:GetAsync(nestedKey)))
        expect.equal(if nested then bytesOf(nested.blob) else nil, buffer.tostring(noise(10)), "read back")

        local limit = if harness.limits then harness.limits.valueBytes else DataStoreFormat.LIMITS.valueBytes
        local fitting = 3 * ((limit - OVERHEAD) // 4)
        expect.equal(OVERHEAD + 4 * math.ceil(fitting / 3) <= limit, true, "the largest buffer fits")
        local accepted = pcall(function()
            store:SetAsync(harness.key("buffersAtLimit"), noise(fitting))
        end)
        expect.truthy(accepted, `a buffer of {fitting} bytes, {OVERHEAD + 4 * fitting // 3} once encoded`)
        local refused = not pcall(function()
            store:SetAsync(harness.key("buffersOverLimit"), noise(fitting + 3))
        end)
        expect.truthy(refused, `a buffer of {fitting + 3} bytes, over the limit of {limit} once encoded`)
    end,
}

return case
