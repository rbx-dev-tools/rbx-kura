-- Constants of the store.

-- The points the core calls a plug-in at, by the name of their member of `PlayerDataTypes.Plugin`.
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
    -- How often `bindPlayers` looks whether a reload of the library answered, before it loads a
    -- player itself: a reload is one load, a few seconds at most.
    RELOAD_POLL_SECONDS = 1,
})
