-- The DateTime codec: round trips, the stored form, and what it refuses. Lune has no DateTime, so
-- the constructor is a stand-in that returns a table with the one property the codec reads.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local dateTimeCodec = require("./dateTimeCodec")
local isStorable = require("../../libraries/isStorable")

type FakeDateTime = { UnixTimestampMillis: number }

local function fromUnixTimestampMillis(millis: number): FakeDateTime
    return { UnixTimestampMillis = millis }
end

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = dateTimeCodec(fromUnixTimestampMillis)

    spec.test("a DateTime is stored as its Unix time in milliseconds and comes back equal", function(expect)
        for _, millis in { 1700000000123, 0, -86400000 } do
            local stored = codec.encode(fromUnixTimestampMillis(millis))
            expect.equal(stored, millis)
            expect.truthy(isStorable(stored), "storable")
            expect.equal(codec.decode(stored), { UnixTimestampMillis = millis }, "round trip")
        end
    end)

    spec.test("decode refuses what is not a whole finite number of milliseconds", function(expect)
        local malformed = list("2026-01-01", 1.5, 0 / 0, math.huge, { 1700000000123 })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value with no whole Unix time in milliseconds", function(expect)
        local wrong = list(1700000000123, {}, { UnixTimestampMillis = 1.5 }, { UnixTimestampMillis = "1" })
        for _, value in wrong do
            expect.fails(function()
                -- The codec takes a `FakeDateTime`; these values are wrong on purpose, and the
                -- cast lets the spec hand them in to see them refused at run time.
                codec.encode(value :: any)
            end, `encode {tostring(value)}`)
        end
    end)
end
