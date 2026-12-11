-- Types of the linearizability checker (`checkLinearizable`): a history of operations on one
-- object, the sequential model that says what each operation answers, and the verdict.

-- One operation of a history. `call` and `ret` are read on one clock that orders the whole history
-- (the bench uses the sequence numbers of its events, which never tie): `a` came before `b` when
-- `a.ret < b.call`. `output` is the answer, compared with what the model answers; nil when the
-- outcome is unknown (the call raised, or was answered that the outcome cannot be told): such an
-- operation may have applied at any point after its call, or never, and its `ret` is `math.huge`.
export type Operation<I> = {
    id: string,
    call: number,
    ret: number,
    input: I,
    output: string?,
    -- Where on the same clock the operation most likely applied, when the history suggests it (the
    -- write that first holds its effect): the search tries it there first. It orders the search
    -- only, never what it accepts, so a wrong hint costs steps and never changes a verdict. Nil:
    -- tried at its return.
    hint: number?,
    -- One line saying what it was, for the timeline: who asked what, and when on the true clock.
    text: string,
}

-- A sequential object: what it holds first, what an operation answers and leaves on a state (a
-- pure function: `step` never changes the state it is given), and a text that is equal for two
-- states exactly when they are equal, for the memo of the search and for the reader. `observes`
-- is true when an operation that gives this answer leaves every state as it is (a refusal, a
-- read): the search places such an operation as soon as its answer fits.
export type Model<S, I> = {
    init: S,
    step: (state: S, input: I) -> (S, string),
    key: (state: S) -> string,
    observes: (input: I, answer: string) -> boolean,
}

-- What the search found: an order (`linearizable`), none (`violated`), or that it gave up past its
-- budget of steps (`undecided`).
export type Phase = "linearizable" | "violated" | "undecided"

-- The search itself (`searchLinearization`). `stuck` is the operation whose return the search could
-- never pass with its answer, `tried` the states it was tried in and refused (at most a few).
export type Search = {
    phase: Phase,
    steps: number,
    stuck: number?,
    tried: { string },
}

-- The verdict of `checkLinearizable`. When `violated`: the operation no order could give its
-- answer (`stuck`, an id), the states the model was in when it was tried, the smallest set of
-- operations found that still admits no order (`conflict`, ids, in call order) and a timeline of
-- that set to read.
export type Verdict = {
    phase: Phase,
    steps: number,
    stuck: string?,
    tried: { string },
    conflict: { string },
    timeline: string,
}

return nil
