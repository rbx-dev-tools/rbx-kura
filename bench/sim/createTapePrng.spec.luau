local SimTypes = require("./SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local createReplayPrng = require("./createReplayPrng")
local createTapePrng = require("./createTapePrng")

return function(spec: SpecTypes.Spec)
    spec.test("a small integer and a chance are choices, the rest the middle of its range", function(expect)
        local asked: { number } = {}
        local random = createTapePrng(function(width: number): number
            table.insert(asked, width)
            return width - 1
        end)
        expect.equal(random.integer(3, 6), 6, "a choice of four, its last value")
        expect.equal(random.integer(1, 8), 8, "eight values is still a choice")
        expect.equal(random.integer(1, 9), 5, "nine values is the middle")
        expect.equal(random.integer(1001, 1100), 1051, "a wide integer is the middle")
        expect.equal(random.integer(7, 7), 7, "one value is no choice")
        expect.equal(random.range(45, 120), 82.5, "a range is its middle")
        expect.equal(random.next(), 0.5, "next is the middle")
        expect.equal(random.chance(0.3), true, "a chance is a choice of two, 1 is true")
        expect.equal(random.chance(0), false, "a chance of 0 is no choice")
        expect.equal(random.chance(1), true, "a chance of 1 is no choice")
        expect.equal(asked, { 4, 8, 2 }, "the widths asked")
    end)

    spec.test("its tape replays the same values with a seeded formula", function(expect)
        local tape: SimTypes.Tape = {}
        local values = { 2, 0, 1 }
        local position = 0
        local random = createTapePrng(function(_width: number): number
            position += 1
            return values[(position - 1) % #values + 1]
        end, tape)
        local function play(source: SimTypes.Prng): { unknown }
            return {
                source.integer(1, 4),
                source.chance(0.05),
                source.chance(0.95),
                source.integer(0, 6),
                source.range(11, 14),
                source.integer(1, 100),
                source.next(),
                source.chance(0),
            }
        end
        local explored = play(random)
        expect.equal(#tape, 8, "one draw a call")
        expect.equal(play(createReplayPrng(tape)), explored, "the replay of the tape")
    end)
end
