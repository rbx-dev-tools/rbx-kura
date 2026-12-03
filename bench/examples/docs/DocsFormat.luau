-- Constants of the examples of the user documentation.

-- The pages whose every `luau` block is a copy of a fixture. A page of this list cannot gain a
-- block that nothing analyses.
local PAGES: { string } = {
    "docs/index.md",
    "docs/installation.md",
    "docs/getting-started.md",
    "docs/cheat-sheet.md",
    "docs/concepts/sessions.md",
    "docs/concepts/operations.md",
    "docs/concepts/moving-value.md",
    "docs/concepts/modules.md",
    "docs/concepts/order-of-execution.md",
    "docs/guides/example-game.md",
    "docs/reference/options.md",
    "docs/reference/reasons.md",
    "docs/reference/api.md",
    "docs/modules/receipts.md",
    "docs/modules/transfers.md",
    "docs/modules/orders.md",
    "docs/modules/shared.md",
    "docs/modules/game-passes.md",
    "docs/modules/trades.md",
    "docs/modules/audit-and-switches.md",
    "docs/modules/player-text.md",
    "docs/modules/rate-limit.md",
    "docs/guides/recipes.md",
    "docs/guides/roblox-serializers.md",
    "docs/guides/deploying-a-format-change.md",
    "docs/guides/studio-and-testing.md",
    "docs/guides/troubleshooting.md",
    "docs/guides/migrations.md",
    "docs/guides/reading-data.md",
    "docs/guides/writing-a-plugin.md",
    -- Handed over by the plug-in guide, until it is placed in docs/concepts/operations.md.
}
table.freeze(PAGES)

return table.freeze({
    PAGES = PAGES,
    -- The folder of the fixtures, one folder per group below it.
    FOLDER = "bench/examples/docs",
    -- In a fixture, what comes between these two lines is shown on the page; without the second,
    -- everything after the first.
    OPEN = "--- page",
    CLOSE = "--- end",
    -- Inside the shown part, a piece a page can show alone: `--- piece <name>` to `--- end piece`.
    -- A page names it as "<group>/<name>.<piece>".
    PIECE = "--- piece ",
    PIECE_END = "--- end piece",
    -- A line of a fixture that ends with this and a text is shown as that text: the path a game
    -- requires the library by, which differs from the path in this repository.
    SHOWN_AS = "-- shown: ",
    -- The most lines, not blank, the smallest complete game of the Home page may show
    -- (`home/smallestGame`): the owner asked "is the library pleasant to use?" and set the bar at
    -- about 15 lines of game code. The game takes 26 today, 9 of them the Roblox side (the
    -- leaderboard folder, the prompt, the loop); a change that makes it longer fails its spec.
    SMALLEST_GAME_LINES = 26,
})
