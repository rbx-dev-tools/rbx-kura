-- Migrations page: a field added to the default, which needs no step.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    type Coins = { balance: number, gems: number }
    local coins = store.slice<<Coins>>({
        key = "coins",
        -- `gems` is new in this build. A player saved before it gets `gems = 0` at their next load.
        default = { balance = 0, gems = 0 },
    })
    --- end
    return coins
end
