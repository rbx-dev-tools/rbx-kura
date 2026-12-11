-- The random source a stream of numbers in [0, 1) gives: each draw takes exactly one of them, so
-- the numbers a run drew are its whole tape. `createPrng` draws them from a xorshift, a replay
-- (`createReplayPrng`) from a tape.
local SimTypes = require("./SimTypes")

local function prngOfUnits(next: () -> number): SimTypes.Prng
    return {
        next = next,
        integer = function(min: number, max: number): number
            return min + math.floor(next() * (max - min + 1))
        end,
        range = function(min: number, max: number): number
            return min + next() * (max - min)
        end,
        chance = function(chance: number): boolean
            return next() < chance
        end,
    }
end

return prngOfUnits
