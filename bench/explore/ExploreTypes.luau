-- Types of the exploration of a scenario's own draws, and of shrinking a failing tape.
local SimTypes = require("../sim/SimTypes")

-- What one run of a scenario tells the exploration, whatever bench ran it.
export type Verdict = {
    -- The requirement ids the run breached, sorted, each once.
    breaches: { string },
    -- How many injections the history recorded (events of kind `injection`).
    injections: number,
}

-- Runs the scenario once, its own stream replaced by `random`, the seven others seeded.
export type RunWith = (random: SimTypes.Prng) -> Verdict

export type Run = {
    -- 1 for the first run.
    index: number,
    -- The choices the run made, in the order it drew them.
    choices: { SimTypes.Choice },
    -- Every draw of the scenario stream, choices and fixed middles alike: what replays the run.
    tape: SimTypes.Tape,
    breaches: { string },
    injections: number,
    -- The error that ended the run before it could be judged, with its stack.
    failure: string?,
}

export type Limits = {
    -- Runs at most; `ExploreFormat.MAX_RUNS` when not given.
    maxRuns: number?,
    -- Choices enumerated per run at most; past them every choice takes its first value.
    -- `ExploreFormat.MAX_CHOICES` when not given.
    maxChoices: number?,
}

export type Report = {
    runs: { Run },
    -- True when every combination of the choices was run, false when `maxRuns` came first.
    complete: boolean,
    -- True when some run drew more choices than `maxChoices`: those were not enumerated.
    truncated: boolean,
}

-- A seeded run, with the choices an explored stream would have made of its draws.
export type SeedCase = {
    seed: number,
    choices: { SimTypes.Choice },
    breaches: { string },
    injections: number,
    failure: string?,
}

export type Shrunk = {
    -- The smallest tape found that still breaches the requirement, its trailing zeros dropped.
    tape: SimTypes.Tape,
    -- The draws the shrunk tape has lower than the one it started from.
    lowered: number,
    -- The runs shrinking took.
    runs: number,
}

-- What a replay token carries: the seed of the seven other streams and the tape of the scenario's.
export type Token = { seed: number, tape: SimTypes.Tape }

return nil
