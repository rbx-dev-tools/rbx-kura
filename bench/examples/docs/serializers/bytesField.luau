-- Slices and operations page, Saving Roblox types: binary data. The game keeps a string of any
-- bytes, and `serializers.bytes` stores it as a buffer, which a data store keeps whole.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    local DEFAULT_PLOT = { name = "My plot", thumbnail = "" } -- `thumbnail`: any bytes, in a string

    local plot = store.slice({
        key = "plot",
        default = DEFAULT_PLOT,
        serializer = Kura.serializers.record(DEFAULT_PLOT, { thumbnail = Kura.serializers.bytes }),
    })
    --- end
    return plot
end
