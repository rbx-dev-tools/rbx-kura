-- Constants of the API snapshot (`lune run api`).
return table.freeze({
    -- The file `lune run api -- --write` writes and the spec compares with the code.
    SNAPSHOT = "bench/api/kura.api.txt",
    -- Between the name of a line and what it is: the part before it is the name a removal or a
    -- rename takes away, the part after it may change in a minor version when it only adds.
    SEPARATOR = " :: ",
    -- How many aliases a type may go through before its body (`Kura.Store = KuraTypes.Store`).
    MAX_ALIASES = 6,
    -- The first lines of the two sections of the snapshot. The 1.0 promise covers the first only.
    STABLE_HEADER = "# stable",
    INTERNAL_HEADER = "# internal: not covered by the 1.0 promise: may change in any 1.x, the modules of the same release follow",
    -- The types of `src/HostTypes.luau` only a module needs. `Origin` and `LoadMode` stay stable: a
    -- game meets them in `allow` requests and in `loadAsync`.
    INTERNAL_TYPES = table.freeze({ "Host", "Moved", "NamedStep", "Plugin", "SaveContext", "StepsMode", "Tried" }),
})
