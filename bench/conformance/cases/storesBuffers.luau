-- A buffer is kept: it reads back with the same bytes, alone or inside a table, through SetAsync
-- and UpdateAsync, and each read is its own copy.
--
-- How it is encoded is measured, and every measure is noted (docs/values.md says how to read the
-- notes): what HttpService:JSONEncode writes for buffers of several sizes and contents (base64 or a
-- zstd frame in `zbase64`), which zstd level of EncodingService gives the same frame, where the
-- form changes with the size, and which writes the service refuses around the point where the
-- JSON of the value reaches the limit. Checked: the form is one of the two and decodes to the same
-- bytes, and what run gh-46513061746-1 measured and the fakes follow (DataStoreFormat): the level,
-- the rule that chooses the form, and a limit on the JSON length that refuses from 4 MiB exactly.
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreFormat = require("../../fakes/DataStoreFormat")
local asTable = require("../../../src/libraries/asTable")
local describeForms = require("../buffers/describeForms")
local makeContent = require("../buffers/makeContent")
local probeLimit = require("../buffers/probeLimit")
local sweepThreshold = require("../buffers/sweepThreshold")

local function bytesOf(value: unknown): string?
    return if type(value) == "buffer" then buffer.tostring(value) else nil
end

local case: ConformanceTypes.Case = {
    name = "a buffer is kept byte for byte, and counts as JSONEncode writes it",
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

        local blob = makeContent("packed", 5000)
        local nestedKey = harness.key("buffersNested")
        store:UpdateAsync(nestedKey, function()
            return { blob = blob, name = "blob" }, nil, nil
        end)
        local seen: string? = nil
        store:UpdateAsync(nestedKey, function(old: unknown)
            local fields = asTable(old)
            seen = if fields then bytesOf(fields.blob) else nil
            return old, nil, nil
        end)
        expect.equal(seen, buffer.tostring(blob), "a buffer in a table, seen by a transform")
        local nested = asTable((store:GetAsync(nestedKey)))
        expect.equal(if nested then bytesOf(nested.blob) else nil, buffer.tostring(blob), "read back")

        local levels = describeForms(harness, expect)
        expect.truthy(
            table.find(levels, DataStoreFormat.ZSTD_LEVEL) ~= nil,
            `JSONEncode compresses at level {DataStoreFormat.ZSTD_LEVEL}, as the fakes do`
        )
        local mismatches = sweepThreshold(harness, levels[1] or DataStoreFormat.ZSTD_LEVEL)
        expect.equal(mismatches, 0, "JSONEncode compresses a buffer on the rule of the fakes")

        local limit = if harness.limits then harness.limits.valueBytes else DataStoreFormat.LIMITS.valueBytes
        local attempts = probeLimit(harness, limit)
        local first = attempts[1]
        expect.truthy(first and first.json < limit and first.accepted, "a buffer whose JSON fits is accepted")
        local refused = false
        for _, attempt in attempts do
            refused = refused or (attempt.kind == "random" and not attempt.accepted)
            expect.equal(
                attempt.accepted,
                attempt.json < limit,
                `{attempt.kind} of {attempt.bytes} bytes: refused exactly from a JSON of {limit} bytes`
            )
        end
        expect.truthy(refused, "an incompressible buffer is refused before four times the limit")
    end,
}

return case
