-- The codec of a CFrame, stored as `{ x, y, z }` when it does not rotate, and otherwise as the
-- twelve numbers of `GetComponents` (position, then the rotation matrix by rows), which give it
-- back exactly. A game passes `CFrame.new` and gets a `Codec<CFrame>`.
local CodecFormat = require("./CodecFormat")
local CodecTypes = require("./CodecTypes")
local readComponents = require("./readComponents")
local storedNumbers = require("./storedNumbers")

local LENGTHS = { CodecFormat.CFRAME_SHORT, CodecFormat.CFRAME_FULL }

local function cframeCodec<V>(new: (
    x: number,
    y: number,
    z: number,
    r00: number,
    r01: number,
    r02: number,
    r10: number,
    r11: number,
    r12: number,
    r20: number,
    r21: number,
    r22: number
) -> V): CodecTypes.Codec<V>
    local identity = CodecFormat.IDENTITY_ROTATION
    return {
        encode = function(value: V): unknown
            local c = readComponents(value)
            for position, expected in identity do
                if c[CodecFormat.CFRAME_SHORT + position] ~= expected then
                    return c
                end
            end
            return { c[1], c[2], c[3] }
        end,
        decode = function(stored: unknown): V
            local n = storedNumbers(stored, LENGTHS, "a stored CFrame")
            if #n == CodecFormat.CFRAME_SHORT then
                local r = identity
                return new(n[1], n[2], n[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
            end
            return new(n[1], n[2], n[3], n[4], n[5], n[6], n[7], n[8], n[9], n[10], n[11], n[12])
        end,
    }
end

return cframeCodec
