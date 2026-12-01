-- Constants of the store.

-- The points the core calls a plug-in at, by the name of their member of `PlayerDataTypes.Plugin`.
-- A module that cannot work without one of them asks `host.supports` before it registers.
local PLUGIN_HOOKS: { [string]: boolean } = {
    merge = true,
    afterSave = true,
    resolveOnLoad = true,
    exitBlocked = true,
    changeBlocked = true,
    allow = true,
    beforeClose = true,
}
table.freeze(PLUGIN_HOOKS)

return table.freeze({
    PLUGIN_HOOKS = PLUGIN_HOOKS,
})
