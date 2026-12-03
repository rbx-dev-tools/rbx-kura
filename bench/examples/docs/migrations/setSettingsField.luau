-- Migrations page: the other fix for a field added inside a nested table, a step that sets it.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    type OldProfile = { title: string, options: { music: boolean, sfx: boolean? } }
    type Profile = { title: string, options: { music: boolean, sfx: boolean } }
    local profile = store.slice<<Profile>>({
        key = "profile",
        default = { title = "", options = { music = true, sfx = true } },
        migrations = {
            {
                up = function(old: OldProfile)
                    old.options.sfx = true
                    return old
                end,
            },
        },
    })
    --- end
    return profile
end
