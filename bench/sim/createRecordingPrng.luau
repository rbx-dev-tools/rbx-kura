-- A random source that draws from `next` (a seeded stream, a tape) and keeps what it drew: every
-- draw on `tape`, as the 32-bit integer behind it, and, when `choices` is given, the draws an
-- explored stream would have made choices of (`createTapePrng`), with the value each one took. The
-- tape is what shrinking lowers; the choices tell which explored case a seeded run met.
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")
local prngOfUnits = require("./prngOfUnits")

local function createRecordingPrng(
    next: () -> number,
    tape: SimTypes.Tape,
    choices: { SimTypes.Choice }?
): SimTypes.Prng
    local inner = prngOfUnits(function(): number
        local unit = next()
        table.insert(tape, unit * SimFormat.UNIT_RANGE)
        return unit
    end)
    return {
        next = inner.next,
        integer = function(min: number, max: number): number
            local value = inner.integer(min, max)
            local width = max - min + 1
            if choices ~= nil and width >= 2 and width <= SimFormat.CHOICE_WIDTH_MAX then
                table.insert(choices, { value = value - min, width = width })
            end
            return value
        end,
        range = inner.range,
        chance = function(chance: number): boolean
            local happens = inner.chance(chance)
            if choices ~= nil and chance > 0 and chance < 1 then
                table.insert(choices, { value = if happens then 1 else 0, width = 2 })
            end
            return happens
        end,
    }
end

return createRecordingPrng
