-- Constants of the simulation core.
return table.freeze({
    -- One engine frame. A live server runs 60 frames a second; 30 halves the cost of a long scenario
    -- and only makes the frame-based loops of a library a little coarser.
    FRAME_SECONDS = 1 / 30,
    -- Unix time of virtual second 0 on the service clock. It falls exactly on a UTC hour boundary,
    -- so a scenario knows where the hourly version boundaries are.
    EPOCH_SECONDS = 1_800_000_000,
    -- Owner of the threads that stand for Roblox services: never frozen, never crashed.
    SERVICE_OWNER = "service",
    -- Owner of the scenario script and of the platform (players, receipts).
    DIRECTOR_OWNER = "director",
    -- Name of the machine the tools of a library run on: not a game server.
    TOOLS_OWNER = "Tools",
    -- The servers of the rest pass (`restPass`): the one every player comes back to once, and the
    -- machine the sweep then runs on. Neither is part of the run that is judged.
    REST_OWNER = "Rest",
    REST_TOOLS_OWNER = "RestTools",
    -- What the rest pass leaves the loads and the releases, and then the sweep, before it stops.
    REST_SECONDS = 600,
    -- Owner reported when no simulated thread is running.
    NO_OWNER = "none",
    -- What `BindToClose` leaves a server before it is killed.
    BIND_TO_CLOSE_SECONDS = 30,
    -- What `os.clock()` reads on a server at the start of a run: a server that has been up a while.
    DEFAULT_UPTIME_SECONDS = 1000,
    -- Guards a run against a thread that never lets time move.
    MAX_STEPS = 500_000_000,
    -- How often a guarded run is checked against its limits of time and memory, in steps.
    GUARD_STEPS = 4096,
    -- What one run may take of the host before it is abandoned, when `--run-seconds` and `--run-mb`
    -- are not given: real seconds, and megabytes of Luau heap (`gcinfo`, garbage not yet collected
    -- included). The one default of every run, in a sweep worker or not. The slowest run of the
    -- bench takes a few seconds and a few hundred megabytes; a run that never comes to rest grows
    -- by gigabytes a minute.
    RUN_LIMITS = table.freeze({ seconds = 300, heapMB = 1024 }),
    -- Independent random streams drawn from one seed.
    STREAM_SCHEDULER = 1,
    STREAM_LATENCY = 2,
    STREAM_FAULTS = 3,
    STREAM_GAME = 4,
    STREAM_SCENARIO = 5,
    STREAM_IDS = 6,
    STREAM_MESSAGING = 7,
    STREAM_CACHE = 8,
    -- A draw is the 32-bit integer of a xorshift over this: a number in [0, 1).
    UNIT_RANGE = 4294967296,
    -- The widest `integer` draw an explored stream enumerates (`createTapePrng`): a wider one, and
    -- every `range` and `next`, takes the middle of its range.
    CHOICE_WIDTH_MAX = 8,
})
