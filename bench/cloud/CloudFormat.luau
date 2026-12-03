-- Constants of the Open Cloud runner: the endpoints it calls and its timings.
return table.freeze({
    -- The environment variables the key and the test place are read from.
    ENV_KEY = "ROBLOX_CI_API_KEY",
    ENV_UNIVERSE = "ROBLOX_CI_UNIVERSE_ID",
    ENV_PLACE = "ROBLOX_CI_PLACE_ID",

    -- Luau execution and data stores.
    CLOUD_V2 = "https://apis.roblox.com/cloud/v2",
    -- Place publishing.
    UNIVERSES_V1 = "https://apis.roblox.com/universes/v1",

    PROJECT = "conformance.project.json",
    OUT = "bench-out/conformance",
    TASK_SOURCE = "bench/cloud/task/main.luau",
    -- The core suite: where its report lands and the script of its tasks.
    CORE_OUT = "bench-out/realcore",
    CORE_TASK_SOURCE = "bench/cloud/task/realcore.luau",

    -- The task is asked to stop by then. Open Cloud accepts 300 seconds at most.
    TASK_TIMEOUT_SECONDS = 290,
    -- How long past its timeout a task is still polled, for the time it spent queued.
    TASK_GRACE_SECONDS = 120,
    POLL_SECONDS = 2,
    -- The states after which a task never changes again.
    FINAL_STATES = table.freeze({ "COMPLETE", "FAILED", "CANCELLED" }),
    -- The most log pages read after a task.
    LOG_PAGES = 10,
    -- The most Luau execution tasks started at once on the test place. Measured on 2026-12-03, runs
    -- gh-47100290248-1 and -2 of the conformance workflow: of six tasks created at the same
    -- instant, five ran and the sixth was answered 429 through every retry, a different role each
    -- time (B, then E); in run gh-47114011077-1 all six ran. Five at once was never refused, so
    -- the core suite starts its tasks in waves (`planWaves`).
    TASKS_AT_ONCE = 5,

    -- A request answered 429 or 5xx is sent again this many times, after this many seconds.
    RETRIES = 3,
    RETRY_SECONDS = 3,

    -- The outside writer: one write to each measurement key per round, then half a second, for
    -- about two minutes at most once the task is seen running (the rounds of `keyInfoInTransform`
    -- came after `staleCacheCommit`, half a minute more). At most 300 Open Cloud
    -- writes a run.
    OUTSIDE_ROUNDS = 150,
    OUTSIDE_ROUND_SECONDS = 0.5,

    -- The version measurement waits for the next UTC hour when it is at most this far.
    HOUR_WINDOW_SECONDS = 75,

    REDACTED = "[redacted]",
})
