-- The fakes' JSONEncode of a buffer against every figure run gh-46513061746-1 measured on the real
-- engine (the conformance case `storesBuffers`, docs/values.md): the JSON length of each content
-- and size, the form of every size from 0 to 200 bytes, and the writes around the size limit.
local DataStoreFormat = require("./DataStoreFormat")
local SpecTypes = require("../spec/SpecTypes")
local compressZstd = require("./compressZstd")
local encodeRobloxJson = require("./encodeRobloxJson")
local makeContent = require("../conformance/buffers/makeContent")
local readFrameHeader = require("./readFrameHeader")

-- The JSON length Roblox wrote, by content, for 0, 1, 1024, 102400, 1048576 and 3145728 bytes.
local SIZES = { 0, 1, 1024, 102400, 1048576, 3145728 }
local MEASURED: { [string]: { number } } = {
    zeros = { 35, 39, 64, 68, 104, 192 },
    repetitive = { 35, 39, 88, 92, 204, 460 },
    packed = { 35, 39, 1108, 97436, 994060, 2982184 },
    random = { 35, 39, 1403, 136571, 1398139, 4194339 },
}

-- The sizes from 0 to 200 bytes Roblox wrote in `zbase64`, as ranges; the others were in base64.
local COMPRESSED: { [string]: { { number } } } = {
    zeros = { { 19, 200 } },
    repetitive = { { 37, 200 } },
    packed = { { 123, 124 }, { 127, 129 }, { 132, 132 }, { 136, 136 }, { 138, 148 }, { 151, 200 } },
    random = {},
}

local function isCompressed(kind: string, size: number): boolean
    for _, range in COMPRESSED[kind] do
        if size >= range[1] and size <= range[2] then
            return true
        end
    end
    return false
end

local function prefixOf(text: string): string
    return string.sub(text, 1, #DataStoreFormat.BUFFER_ZJSON_PREFIX)
end

return function(spec: SpecTypes.Spec)
    spec.test("each content and size measured has Roblox's JSON length", function(expect)
        for kind, lengths in MEASURED do
            for index, size in SIZES do
                local length = #encodeRobloxJson(makeContent(kind, size))
                if kind == "packed" and size == 102400 then
                    -- Roblox tunes zstd to a size it is told, between 16 KiB and 256 KiB; Lune
                    -- cannot, and its frame of data that compresses partly is a little shorter.
                    expect.near(length, lengths[index], lengths[index] * 0.005, `{kind} {size}`)
                else
                    expect.equal(length, lengths[index], `{kind} {size}`)
                end
            end
        end
    end)

    spec.test("every size from 0 to 200 bytes takes the form Roblox gave it", function(expect)
        for kind in MEASURED do
            local whole = makeContent(kind, 200)
            for size = 0, 200 do
                local bytes = buffer.create(size)
                buffer.copy(bytes, 0, whole, 0, size)
                local compressed = prefixOf(encodeRobloxJson(bytes)) == DataStoreFormat.BUFFER_ZJSON_PREFIX
                expect.equal(compressed, isCompressed(kind, size), `{kind} {size}`)
            end
        end
    end)

    spec.test("a frame past the window of level 1 declares its size after a window descriptor", function(expect)
        for _, case in { { 524288, 0xA0, 9 }, { 524289, 0x80, 10 }, { 1048576, 0x80, 10 } } do
            local frame = buffer.tostring(compressZstd(buffer.create(case[1]), 1))
            local header = readFrameHeader(frame)
            expect.equal(if header then header.descriptor else nil, case[2], `descriptor, {case[1]} bytes`)
            expect.equal(if header then header.length else nil, case[3], `header length, {case[1]} bytes`)
            expect.equal(if header then header.contentSize else nil, case[1], `content size, {case[1]} bytes`)
        end
        -- Roblox's frame of 1 MiB of zeros starts 28b52ffd804800001000: the window is 512 KiB.
        local frame = buffer.tostring(compressZstd(buffer.create(1048576), 1))
        expect.equal(string.sub(frame, 1, 10), "\x28\xB5\x2F\xFD\x80\x48\x00\x00\x10\x00")
    end)

    spec.test("the writes around the limit have the JSON lengths Roblox gave them", function(expect)
        local writes: { { kind: string, bytes: number, json: number } } = {
            { kind = "random", bytes = 3145701, json = 4194303 },
            { kind = "random", bytes = 3145702, json = 4194307 },
            { kind = "zeros", bytes = 6291456, json = 320 },
            { kind = "packed", bytes = 4423497, json = 4194304 },
            { kind = "packed", bytes = 4423498, json = 4194308 },
        }
        for _, write in writes do
            expect.equal(
                #encodeRobloxJson(makeContent(write.kind, write.bytes)),
                write.json,
                `{write.kind} {write.bytes}`
            )
        end
        expect.equal(DataStoreFormat.LIMITS.valueBytes, 4194304, "4,194,303 accepted, 4,194,304 refused")
    end)
end
