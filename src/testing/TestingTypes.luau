-- Types of the simulated mode that ships to games (requirement A8): synchronous services with a
-- clock the test moves, and failures on demand.
local ServiceTypes = require("../core/services/ServiceTypes")

export type FailWhen = "before" | "after"

-- What a seeded story does to the next write of a key: nothing special, or one of the faults above.
export type StoryFault = FailWhen | "none"

-- One simulated experience: data stores every server shares, and one clock.
export type MemoryWorld = {
    -- The services of one more server, with its own job id.
    server: (jobId: string) -> ServiceTypes.Services,
    -- Moves the clocks forward and runs, in order, everything that became due on the way.
    advance: (seconds: number) -> (),
    -- What a key holds, as a copy; nil when it holds nothing.
    stored: (store: string, key: string) -> unknown,
    -- Writes a key from outside any server, as a tool would.
    put: (store: string, key: string, value: unknown) -> (),
    -- The next call of `op` ("UpdateAsync" or "GetAsync") on `key` fails once: "before" fails it
    -- with nothing written, "after" lets the write land and then fails the call. Asked twice, the
    -- two calls after this one fail, in the order asked.
    failNext: (op: string, key: string, when: FailWhen) -> (),
    -- The server stops where it stands, for good: nothing of it that waits runs again (a crash).
    stop: (jobId: string) -> (),
    -- Everything of the server that waits is held until `thaw`, while the clocks go on. When it
    -- resumes, what is overdue runs at once.
    freeze: (jobId: string) -> (),
    thaw: (jobId: string) -> (),
    -- While set, every call of every server fails with nothing written.
    setOutage: (down: boolean) -> (),
    -- Runs the BindToClose callbacks of one server.
    close: (jobId: string) -> (),
    -- What the servers reported, in order.
    warnings: { string },
    failures: { string },
    counts: { [string]: number },
}

return nil
