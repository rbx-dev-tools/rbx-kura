-- Migrations page: the other fix for a field added inside a nested table, a step that sets it.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    type OldProfile = { title: string, settings: { music: boolean, sfx: boolean? } }
    type Profile = { title: string, settings: { music: boolean, sfx: boolean } }
    local profile = store.slice<<Profile>>({
        key = "profile",
        default = { title = "", settings = { music = true, sfx = true } },
        migrations = {
            {
                up = function(old: OldProfile)
                    old.settings.sfx = true
                    return old
                end,
            },
        },
    })
    --- end
    return profile
end
