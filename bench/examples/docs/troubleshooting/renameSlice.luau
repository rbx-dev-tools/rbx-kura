-- Troubleshooting page: renaming the key of a slice on purpose.
local Kura = require("../../../../src")

--- page
return function(store: Kura.Store)
    -- The slice was declared with `key = "setting"` before: it is now retired.
    store.retiredSlice({ key = "setting" })
    -- The first step of the new slice moves the old data in, on every record that holds it.
    return store.slice({
        key = "settings",
        default = { music = true },
        migrations = {
            {
                reads = { setting = "retired" },
                move = function(_, sources)
                    return sources.setting
                end,
            },
        },
    })
end
