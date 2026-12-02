-- Types of the switches module (design 11.6, requirement X1).

export type Cleanup = () -> ()

-- The services the module runs on, as plain functions: each is a member of the core's
-- `Services` (`clocks.clock`, `clocks.time`, `tasks.spawn`, `tasks.wait`, `report.warn`,
-- `report.count`). They are not taken as the tables of the core, so a member the core adds to
-- one of them changes nothing here.
export type Ports = {
    -- The value of the switches key as the service holds it now: a read without the cache
    -- (`dataStores.getFresh` of the core, on the store and key the naming function gives for
    -- SwitchFormat.STORE_KIND). Yields. Raises when the read fails.
    read: () -> unknown,
    clock: () -> number,
    time: () -> number,
    spawn: (fn: () -> ()) -> (),
    wait: (seconds: number) -> number,
    warn: (message: string) -> (),
    count: (name: string, amount: number) -> (),
}

export type Config = {
    -- What each switch is when the key does not exist, and when the key does not name it.
    defaults: { [string]: boolean }?,
    -- Whether moves of value are refused while the switches cannot be read. True when absent:
    -- blocked by default (X1).
    blockMovesWhenUnreadable: boolean?,
    -- The data store of the switches key, chosen by the game and used as is (N3), with the
    -- characters of `storeName`. Absent: `<storeName>.switches`.
    storeName: string?,
}

export type Switches = {
    -- The switch as last read. False for a name nobody set, and for every name while the
    -- switches cannot be read. Never yields.
    get: (name: string) -> boolean,
    -- Whether the last successful read is recent enough to be believed. Computed from the clock
    -- at the call: no timer moves it.
    readable: () -> boolean,
    -- Seconds since the read the answers come from was sent, or nil before the first one.
    age: () -> number?,
    -- Called when the answer of `get` changes for a name, at the read that shows it.
    onChanged: (listener: (name: string, on: boolean) -> ()) -> Cleanup,
    -- Reads now. Yields. Returns whether the read succeeded.
    refreshAsync: () -> boolean,
    -- Ends the polling.
    stop: () -> (),
}

return nil
