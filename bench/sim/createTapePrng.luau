-- A random source driven by a chooser instead of a seed, for the exploration of a scenario's own
-- draws (`bench/explore`). An `integer(a, b)` of at most `SimFormat.CHOICE_WIDTH_MAX` values is a
-- choice of that width, a `chance` strictly between 0 and 1 a choice of two (value 1 is true); a
-- wider `integer`, every `range` and every `next` take the middle of their range, with no choice.
-- So the tree of a story is the few small draws it is about: what to inject, where, on whom.
--
-- `tape`, when given, receives for each draw the 32-bit integer a seeded stream would have drawn
-- to give the same value, so a replay of that tape (`createReplayPrng`) runs the same story. The
-- idea of one chooser behind every draw is sert's (`sert.sim.explore`, see docs/bench.md).
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")

local UNIT = SimFormat.UNIT_RANGE
local MIDDLE = UNIT / 2

local function createTapePrng(choose: SimTypes.Chooser, tape: SimTypes.Tape?): SimTypes.Prng
    local function keep(raw: number)
        if tape ~= nil then
            table.insert(tape, math.clamp(math.floor(raw), 0, UNIT - 1))
        end
    end

    return {
        next = function(): number
            keep(MIDDLE)
            return 0.5
        end,
        integer = function(min: number, max: number): number
            local width = max - min + 1
            if width < 2 then
                keep(0)
                return min
            elseif width > SimFormat.CHOICE_WIDTH_MAX then
                keep(MIDDLE)
                return min + math.floor(width / 2)
            end
            local value = choose(width)
            -- The middle of the slice of [0, 1) a seeded stream maps to this value.
            keep((value + 0.5) * UNIT / width)
            return min + value
        end,
        range = function(min: number, max: number): number
            keep(MIDDLE)
            return min + (max - min) / 2
        end,
        chance = function(chance: number): boolean
            if chance <= 0 or chance >= 1 then
                keep(MIDDLE)
                return chance >= 1
            end
            local happens = choose(2) == 1
            -- A number below `chance` makes it happen, one above it does not.
            keep(if happens then chance / 2 * UNIT else (1 + chance) / 2 * UNIT)
            return happens
        end,
    }
end

return createTapePrng
