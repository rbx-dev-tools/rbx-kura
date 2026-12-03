-- Migrations page: a field added inside a nested table of the default, filled with `reconcile`.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    type Profile = { title: string, options: { music: boolean, volume: number, sfx: boolean } }
    local profile = store.slice<<Profile>>({
        key = "profile",
        -- `options.sfx` is new in this build: `reconcile` fills it inside `options` too.
        default = { title = "", options = { music = true, volume = 1, sfx = true } },
        reconcile = true,
    })
    --- end
    return profile
end
