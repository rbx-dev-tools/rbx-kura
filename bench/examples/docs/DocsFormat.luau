-- Constants of the examples of the user documentation.

-- The pages whose every `luau` block is a copy of a fixture. A page of this list cannot gain a
-- block that nothing analyses.
local PAGES: { string } = {
    "docs/index.md",
    "docs/reference/options.md",
    "docs/reference/reasons.md",
    "docs/modules/receipts.md",
    "docs/modules/transfers.md",
    "docs/modules/orders.md",
    "docs/modules/trades.md",
    "docs/modules/audit-and-switches.md",
    "docs/modules/player-text.md",
    "docs/guides/recipes.md",
    "docs/guides/roblox-codecs.md",
    "docs/guides/deploying-a-format-change.md",
    "docs/guides/studio-and-testing.md",
    "docs/guides/troubleshooting.md",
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
    -- A line of a fixture that ends with this and a text is shown as that text: the path a game
    -- requires the library by, which differs from the path in this repository.
    SHOWN_AS = "-- shown: ",
})
