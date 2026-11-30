-- Types of the immutability study (docs/immutability.md): the realistic slices it measures, the
-- operations written in each style, and what a measure gives back.

export type Enchantment = { name: string, level: number }

-- An item is never a bare number: a table with several fields and nested tables, as a real game
-- stores it. A stackable has `count`; a tool has `durability`; equipment has bonuses and
-- enchantments; a few big items carry long modifier lists.
export type Item = {
    id: string,
    kind: string,
    count: number,
    durability: number?,
    maxDurability: number?,
    enchantments: { Enchantment },
    bonuses: { [string]: number },
    modifiers: { { stat: string, amount: number, source: string } },
    createdAt: number,
    origin: { source: string, place: string },
}

export type Inventory = { items: { Item }, nextId: number }

export type Quest = { progress: number, goal: number, done: boolean, claimed: boolean, rewards: { [string]: number } }
export type Quests = { [string]: Quest }

export type Coins = { balance: number }

-- Where the operations act, chosen once per inventory so every style works on the same items.
export type Targets = {
    tool: number, -- a worn tool
    equipment: number, -- an item with bonuses and enchantments
    stack: number, -- a stackable with count >= 2
    other: number, -- a second slot, for a move
    last: number, -- the slot `remove` takes out
}

-- An operation's run in the library's shape, without the result: the old value in, the new value
-- out. A style is a set of these, one per operation of the study.
export type Run<T> = (data: T, targets: Targets) -> T

-- An operation written in the mutable style: it changes the value it is given, in place.
export type Mutate<T> = (data: T, targets: Targets) -> ()

export type InventoryOps<F> = {
    wear: F,
    addBonus: F,
    addEnchantment: F,
    stack: F,
    split: F,
    move: F,
    remove: F,
    add: F,
    repairAll: F,
}

-- How an option turns an old value into a new one: given the old (frozen) value and the targets,
-- returns the new value. `transient` counts the tables the option made and dropped (the deep copy
-- of option B, the proxies of option C).
export type Runner<T> = (old: T, targets: Targets, stats: Stats) -> T

export type Stats = { transient: number }

-- The spread of the rounds of a measure.
export type Timing = { median: number, low: number, high: number, q1: number, q3: number }

-- One timed measure: `run` performs the operation once, from the same old value every time. It is
-- made inside the variant, so it is compiled as the variant's code is (natively or not).
export type Measure = {
    group: string, -- "small", "inventory" or "compare"
    row: string,
    option: string,
    run: () -> (),
}

-- What a variant builds before timing: the slices, frozen as the library holds them, and the
-- measures over them, in a fixed order.
export type Plan = {
    items: number,
    tables: number,
    buildMs: number,
    freezeMs: number,
    measures: { Measure },
}

-- One fact of the Luau table case, as observed: `ok` when it held, `detail` what was seen.
export type Check = { what: string, ok: boolean, detail: string }

-- The same modules of the study, loaded once as they are and once with `--!native` on the real
-- engine: what the driver times, interleaved, so the two compare on the same server.
export type Variant = {
    name: string,
    buildPlan: () -> Plan,
    -- Runs `run` `batch` times; gives the seconds it took and the growth of the heap, in KB.
    timeRound: (run: () -> (), batch: number) -> (number, number),
    -- A numeric loop of `count` turns, the probe of native code generation.
    spin: (count: number) -> number,
    observeSemantics: () -> { Check },
}

export type Settings = {
    rounds: number,
    task: number,
    -- Seconds since the start after which no measure starts; nil for no limit.
    deadline: number?,
    clock: () -> number,
    -- Hands control back to the engine between two timed rounds; nil in Lune. A Roblox script that
    -- runs about ten seconds without yielding is stopped ("Script timeout: exhausted allowed
    -- execution time"), which ended both tasks of the first run on the real engine.
    yield: (() -> ())?,
}

-- The records the driver emits, one per line, read back by the report.
export type MetaRecord = {
    kind: "meta",
    task: number,
    variant: string,
    luau: string,
    rounds: number,
    items: number,
    tables: number,
    buildMs: number,
    freezeMs: number,
}
export type ProbeRecord = { kind: "probe", task: number, variant: string, seconds: { number } }
export type ShapeRecord = {
    kind: "shape",
    task: number,
    operation: string,
    kept: { [string]: number },
    seen: { [string]: number },
    drafts: number,
}
export type TimeRecord = {
    kind: "time",
    task: number,
    variant: string,
    group: string,
    row: string,
    option: string,
    batch: number,
    -- Microseconds per operation, one per round.
    rounds: { number },
    -- Net growth of the heap per operation, bytes, one per round: a lower bound of what was
    -- allocated, since the collector may run inside a round.
    heap: { number },
}
export type CheckRecord = { kind: "check", task: number, variant: string, what: string, ok: boolean, detail: string }
export type EndRecord = { kind: "end", task: number, seconds: number, stopped: string? }

-- Every record of a run, sorted by kind.
export type Results = {
    metas: { MetaRecord },
    probes: { ProbeRecord },
    shapes: { ShapeRecord },
    times: { TimeRecord },
    checks: { CheckRecord },
    ends: { EndRecord },
    unreadable: number,
}

-- One task of a run on the real engine, as the runner saw it end.
export type TaskRun = { state: string, error: string?, seconds: number }

-- A results file: what the Lune pass or a run on the real engine wrote.
export type ResultsFile = {
    suite: string,
    simulated: boolean,
    tasks: { TaskRun },
    records: { unknown },
}

-- One column of numbers in the report: a runtime and a variant of the code.
export type Source = { label: string, results: Results, variant: string }

-- A measure of one source, its rounds pooled over every task, and the median of each task apart.
export type Cell = { rounds: { number }, heap: { number }, taskMedians: { number } }

return nil
