-- The fakes' HttpService:JSONEncode and JSONDecode, fact by fact. The two frames below are Roblox's
-- own output for a buffer, quoted in Roblox developer forum threads ("Generating zstd compressed
-- data to please JSONDecode" and "Fast & Typed Base64 Encoder/Decoder"); the rest is measured by
-- the conformance case `storesBuffers` on the real engine.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SpecTypes = require("../spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local compressZstd = require("./compressZstd")
local createBackend = require("./createBackend")
local createPrng = require("../sim/createPrng")
local createScheduler = require("../sim/createScheduler")
local decodeBase64 = require("./decodeBase64")
local decodeRobloxJson = require("./decodeRobloxJson")
local encodeBase64 = require("./encodeBase64")
local encodeRobloxJson = require("./encodeRobloxJson")
local readFrameHeader = require("./readFrameHeader")

local function noise(length: number): buffer
    local bytes = buffer.create(length)
    local random = createPrng(7)
    for index = 0, length - 1 do
        buffer.writeu8(bytes, index, random.integer(0, 255))
    end
    return bytes
end

local function bytesOf(value: unknown): string?
    return if type(value) == "buffer" then buffer.tostring(value) else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("Roblox's frames for a buffer come out byte for byte", function(expect)
        expect.equal(
            encodeRobloxJson(buffer.fromstring(string.rep("HelloFromRoblox", 4))),
            '{"m":null,"t":"buffer","zbase64":"KLUv/SA8rQAAeEhlbGxvRnJvbVJvYmxveAEAijnr"}'
        )
        expect.equal(
            encodeRobloxJson(buffer.fromstring(string.rep("1234567890", 10))),
            '{"m":null,"t":"buffer","zbase64":"KLUv/SBkjQAAUDEyMzQ1Njc4OTABANepIAE="}'
        )
    end)

    spec.test("a frame is a single segment that declares its content size", function(expect)
        for _, case in { { 60, 0x20, 6 }, { 300, 0x60, 7 }, { 65791, 0x60, 7 }, { 65792, 0xA0, 9 } } do
            local header = readFrameHeader(buffer.tostring(compressZstd(buffer.create(case[1]), 3)))
            expect.equal(if header then header.descriptor else nil, case[2], `descriptor, {case[1]} bytes`)
            expect.equal(if header then header.contentSize else nil, case[1], `content size, {case[1]} bytes`)
            expect.equal(if header then header.length else nil, case[3], `header length, {case[1]} bytes`)
        end
        expect.equal(readFrameHeader("not a frame"), nil)
    end)

    spec.test("a buffer is compressed only when its frame is two bytes shorter or more", function(expect)
        local prefix = #DataStoreFormat.BUFFER_JSON_PREFIX
        expect.equal(encodeRobloxJson(buffer.create(0)), DataStoreFormat.BUFFER_JSON_PREFIX .. '"}', "empty")
        expect.equal(encodeRobloxJson(buffer.create(1)), DataStoreFormat.BUFFER_JSON_PREFIX .. 'AA=="}', "one byte")
        local random = encodeRobloxJson(noise(1000))
        expect.equal(string.sub(random, 1, prefix), DataStoreFormat.BUFFER_JSON_PREFIX, "noise stays in base64")
        expect.equal(#random, prefix + 1336 + 2)
        local zeros = encodeRobloxJson(buffer.create(1000))
        expect.equal(string.sub(zeros, 1, prefix + 1), DataStoreFormat.BUFFER_ZJSON_PREFIX, "zeros are compressed")
    end)

    spec.test("JSONDecode gives back the bytes of either form, inside tables too", function(expect)
        local blob, listed = buffer.create(5000), noise(40)
        local mixed: { unknown } = { listed, 3 }
        local back =
            asTable(decodeRobloxJson(encodeRobloxJson({ blob = blob, small = buffer.fromstring("xyz"), list = mixed })))
        local list = if back then asTable(back.list) else nil
        expect.equal(bytesOf(if back then back.blob else nil), buffer.tostring(blob))
        expect.equal(bytesOf(if back then back.small else nil), "xyz")
        expect.equal(bytesOf(if list then list[1] else nil), buffer.tostring(listed))
        expect.equal(if list then list[2] else nil, 3)
        for length = 0, 10 do
            local bytes = noise(length)
            expect.equal(buffer.tostring(decodeBase64(encodeBase64(bytes))), buffer.tostring(bytes), `{length} bytes`)
        end
        expect.fails(function()
            decodeBase64("abc")
        end, "a length that is not a multiple of 4")
        expect.fails(function()
            decodeBase64("a=bc")
        end, "padding in the middle")
    end)

    spec.test("the fake data store refuses a value from its JSONEncode length on", function(expect)
        local zeros = buffer.create(100_000)
        local figures = DataStoreFormat.LIMITS
        local limits: DataStoreTypes.Limits = {
            experienceBase = figures.experienceBase,
            experienceReadPerPlayer = figures.experienceReadPerPlayer,
            experienceWritePerPlayer = figures.experienceWritePerPlayer,
            serverBase = figures.serverBase,
            serverPerPlayer = figures.serverPerPlayer,
            serverStartMinutes = figures.serverStartMinutes,
            serverCapMinutes = figures.serverCapMinutes,
            queueLength = figures.queueLength,
            keyBytesPerMinute = figures.keyBytesPerMinute,
            valueBytes = #encodeRobloxJson({ blob = zeros }) + 1,
        }
        local backend = createBackend(createScheduler(createPrng(1)), limits, function() end)
        backend.write("s", "fits", { blob = zeros }, nil, "A", "SetAsync")
        expect.fails(function()
            backend.write("s", "over", { blob = zeros, n = 1 }, nil, "A", "SetAsync")
        end, "six bytes more")
        expect.truthy(limits.valueBytes < 1000, "100 KB of zeros count as their compressed form")
    end)
end
