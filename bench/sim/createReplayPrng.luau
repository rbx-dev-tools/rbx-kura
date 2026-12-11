-- A random source that reads its draws from a tape (`SimTypes.Tape`) instead of a xorshift: the
-- tape of a seeded run replays that run, a shrunk tape replays the smaller case. Past the end of
-- the tape every draw is 0, the smallest, so a tape ends where its last draw that is not 0 is.
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")
local prngOfUnits = require("./prngOfUnits")

local function createReplayPrng(tape: SimTypes.Tape): SimTypes.Prng
    local position = 0
    return prngOfUnits(function(): number
        position += 1
        return (tape[position] or 0) / SimFormat.UNIT_RANGE
    end)
end

return createReplayPrng
