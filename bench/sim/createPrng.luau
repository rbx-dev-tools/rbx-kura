-- A seeded random source (xorshift32). `stream` gives independent sequences from one seed, so the
-- scheduler's choices do not shift when a scenario draws one more number.
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")
local prngOfUnits = require("./prngOfUnits")

local TWO_32 = SimFormat.UNIT_RANGE

local function createPrng(seed: number, stream: number?): SimTypes.Prng
    -- Mixed with two odd constants so nearby seeds and streams start far apart. Both products stay
    -- below 2^53, so the arithmetic is exact.
    local state = bit32.bxor((seed * 2654435761) % TWO_32, (((stream or 0) + 1) * 2246822519) % TWO_32)
    if state == 0 then
        state = 0x9E3779B9
    end

    local function nextRaw(): number
        state = bit32.bxor(state, bit32.lshift(state, 13))
        state = bit32.bxor(state, bit32.rshift(state, 17))
        state = bit32.bxor(state, bit32.lshift(state, 5))
        return state
    end

    -- The first outputs of a xorshift still carry the pattern of the seed.
    for _ = 1, 8 do
        nextRaw()
    end

    return prngOfUnits(function(): number
        return nextRaw() / TWO_32
    end)
end

return createPrng
