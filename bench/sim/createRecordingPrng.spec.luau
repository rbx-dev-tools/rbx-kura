local SimTypes = require("./SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local createPrng = require("./createPrng")
local createRecordingPrng = require("./createRecordingPrng")
local createReplayPrng = require("./createReplayPrng")

local function play(source: SimTypes.Prng): { unknown }
    local values: { unknown } = {}
    for _ = 1, 20 do
        table.insert(values, source.integer(1, 4))
        table.insert(values, source.chance(0.3))
        table.insert(values, source.range(45, 120))
        table.insert(values, source.integer(1, 100))
        table.insert(values, source.next())
    end
    return values
end

return function(spec: SpecTypes.Spec)
    spec.test("a recorded stream draws what the seeded one draws, and its tape replays it", function(expect)
        local tape: SimTypes.Tape = {}
        local recorded = play(createRecordingPrng(createPrng(5, 5).next, tape))
        expect.equal(recorded, play(createPrng(5, 5)), "the seeded values")
        expect.equal(#tape, 100, "one draw a call")
        for _, draw in tape do
            expect.truthy(draw % 1 == 0 and draw >= 0 and draw < 2 ^ 32, "a 32-bit integer")
        end
        expect.equal(play(createReplayPrng(tape)), recorded, "the replay")
    end)

    spec.test("it records the draws an explored stream would have made choices of", function(expect)
        local choices: { SimTypes.Choice } = {}
        local random = createRecordingPrng(createPrng(9, 5).next, {}, choices)
        local injection = random.integer(1, 4)
        random.range(20, 120)
        local happens = random.chance(0.5)
        random.integer(1, 100)
        random.chance(0)
        expect.equal(choices, {
            { value = injection - 1, width = 4 },
            { value = if happens then 1 else 0, width = 2 },
        }, "the choices")
    end)

    spec.test("a replay draws 0 past the end of its tape", function(expect)
        local random = createReplayPrng({ 2 ^ 31 })
        expect.equal(random.next(), 0.5, "the tape")
        expect.equal(random.integer(3, 9), 3, "past the end, the smallest")
        expect.equal(random.chance(0.01), true, "past the end, a chance happens")
    end)
end
