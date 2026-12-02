-- Constants of the completion harness (requirement A16).
return table.freeze({
    -- A mark: `--[[@name]]` or `--[[@name=text]]`.
    MARKER_PATTERN = "%-%-%[%[@([%w%.]+)(=?)(.-)%]%]",
    -- The program, unless the `LUAU_LSP` environment variable names another.
    PROGRAM = "luau-lsp",
    -- The flags `luau-lsp analyze` is given for this repository; the solver flag is added to them.
    -- The definitions declare the Roblox globals `findRobloxEngine` reads, the only ones the
    -- library names (design 3.1).
    FLAGS = table.freeze({
        "--definitions=@robloxGlobals=.lune/definitions/robloxGlobals.d.luau",
        "--flag:LuauTypeInferIterationLimit=1000000",
        "--flag:LuauTypeInferRecursionLimit=1000000",
    }),
    -- The platform the repository analyses on: the library names no Roblox global but the five
    -- `findRobloxEngine` reads, which the definitions of FLAGS declare.
    PLATFORM = "standard",
    -- Completion item kinds left out of the report: keywords (14) and snippets (15).
    LEFT_OUT_KINDS = table.freeze({ [14] = true, [15] = true }),
    -- Diagnostics that count: errors (1) and warnings (2).
    COUNTED_SEVERITY = 2,
    -- Seconds one solver may take over every fixture before the harness gives up.
    TIMEOUT_SECONDS = 180,
    -- The fixtures, from the root of the repository.
    FIXTURE_DIRECTORY = "bench/completion/fixtures",
})
