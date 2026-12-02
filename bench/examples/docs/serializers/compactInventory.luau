-- Slices and operations page, Saving Roblox types: a large slice packed into one buffer by the
-- opt-in compact form. The game still reads and changes a plain table.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    local serializers = Kura.serializers
    local DEFAULT_INVENTORY = { items = {} :: { string } }

    local inventory = store.slice({
        key = "inventory",
        default = DEFAULT_INVENTORY,
        serializer = serializers.compact(serializers.plain(DEFAULT_INVENTORY)),
    })
    --- end
    return inventory
end
