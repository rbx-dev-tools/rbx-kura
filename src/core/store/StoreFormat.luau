-- Constants of the store.

-- The points the core calls a plug-in at, by the name of their member of `KuraTypes.Plugin`.
-- A module that cannot work without one of them asks `host.supports` before it registers.
local PLUGIN_HOOKS: { [string]: boolean } = {
    merge = true,
    afterSave = true,
    resolveOnLoad = true,
    moveBlocked = true,
    changeBlocked = true,
    allow = true,
    beforeClose = true,
    switchOn = true,
}
table.freeze(PLUGIN_HOOKS)

return table.freeze({
    PLUGIN_HOOKS = PLUGIN_HOOKS,
    -- The key of a store its host lives under (`attachHost`, `hostOf`): a table, so that no name of
    -- the game collides with it and no completion offers it.
    HOST_KEY = table.freeze({}),
    -- How often `bindPlayersAsync` looks whether a reload of the library answered, before it loads a
    -- player itself: a reload is one load, a few seconds at most.
    RELOAD_POLL_SECONDS = 1,
    -- What `bindPlayersAsync` shows a player it sends away, when the game gives no messages.
    LOAD_FAILED_MESSAGE = "Your data could not be loaded. Please rejoin.",
    SESSION_LOST_MESSAGE = "You joined another server.",
})
