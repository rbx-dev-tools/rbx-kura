-- Shrinks the tape of a run that breached `id` (`shrinkTape`, each candidate replayed with
-- `createReplayPrng`) and tells the result: what was lowered, then the command that replays the
-- shrunk case, `replayCommand` followed by `--tape <token>`.
local ExploreTypes = require("./ExploreTypes")
local SimTypes = require("../sim/SimTypes")
local createReplayPrng = require("../sim/createReplayPrng")
local encodeTape = require("./encodeTape")
local shrinkTape = require("./shrinkTape")

local function shrinkToToken(
    tape: SimTypes.Tape,
    seed: number,
    id: string,
    runWith: ExploreTypes.RunWith,
    replayCommand: string
): string
    local shrunk = shrinkTape(tape, id, function(candidate: SimTypes.Tape): { string }
        return runWith(createReplayPrng(candidate)).breaches
    end)
    local token = encodeTape({ seed = seed, tape = shrunk.tape })
    return `shrunk on {id} in {shrunk.runs} runs: {shrunk.lowered} of {#tape} draws lowered, `
        .. `{#shrunk.tape} before the trailing zeros\n  {replayCommand} --tape {token}\n`
end

return shrinkToToken
