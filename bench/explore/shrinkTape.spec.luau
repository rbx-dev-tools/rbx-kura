local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local createPrng = require("../sim/createPrng")
local createRecordingPrng = require("../sim/createRecordingPrng")
local createReplayPrng = require("../sim/createReplayPrng")
local shrinkTape = require("./shrinkTape")

-- A story that breaches `E2` when its third draw is 4 or more, and `T1` whenever its first is 9.
local function story(random: SimTypes.Prng): { string }
    local first = random.integer(1, 10)
    random.range(45, 120)
    local third = random.integer(0, 7)
    random.chance(0.5)
    local breaches: { string } = {}
    if third >= 4 then
        table.insert(breaches, "E2")
    end
    if first == 9 then
        table.insert(breaches, "T1")
    end
    return breaches
end

return function(spec: SpecTypes.Spec)
    spec.test("the draws that do not matter go to 0, the one that does to the smallest that fails", function(expect)
        -- A seed whose third draw breaches E2.
        local seed, tape = 0, {}
        repeat
            seed += 1
            tape = {}
        until table.find(story(createRecordingPrng(createPrng(seed, 5).next, tape)), "E2") ~= nil
        local shrunk = shrinkTape(tape, "E2", function(candidate: SimTypes.Tape): { string }
            return story(createReplayPrng(candidate))
        end)
        expect.equal(#shrunk.tape, 3, "the draws past the third are 0, and dropped")
        expect.equal(shrunk.tape[1], 0, "first")
        expect.equal(shrunk.tape[2], 0, "second")
        local replay = createReplayPrng(shrunk.tape)
        replay.integer(1, 10)
        replay.range(45, 120)
        expect.equal(replay.integer(0, 7), 4, "the third, at the smallest value that breaches")
        expect.truthy(table.find(story(createReplayPrng(shrunk.tape)), "E2") ~= nil, "still breaches")
        expect.truthy(shrunk.lowered >= 3, "lowered")
    end)

    spec.test("shrinking keeps the requirement it was asked for and stays within its runs", function(expect)
        local tape: SimTypes.Tape = { 0.85 * 2 ^ 32, 2 ^ 31, 0.9 * 2 ^ 32, 2 ^ 31 }
        local runs = 0
        local shrunk = shrinkTape(tape, "T1", function(candidate: SimTypes.Tape): { string }
            runs += 1
            return story(createReplayPrng(candidate))
        end, 5)
        expect.equal(runs, 5, "the bound")
        expect.equal(shrunk.runs, 5, "counted")
        expect.truthy(table.find(story(createReplayPrng(shrunk.tape)), "T1") ~= nil, "T1 still breached")
    end)

    spec.test("a candidate that throws is not the same failure", function(expect)
        local shrunk = shrinkTape({ 2 ^ 31 }, "E2", function(candidate: SimTypes.Tape): { string }
            if candidate[1] == nil then
                error("abandoned")
            end
            return { "E2" }
        end)
        expect.truthy(shrunk.tape[1] ~= nil and shrunk.tape[1] > 0, "kept above 0")
    end)
end
