-- Testing and resetting page: the smallest test setup, a store whose data lives in memory.
local Kura = require("../../../../src")

return function(services: Kura.Services)
    --- page
    -- Every Play starts from the defaults, and nothing is written to Roblox's data stores.
    local store = Kura.createStore({ services = services, storeName = "mygame", storage = "memory" }) -- shown: local store = Kura.createStore({ storeName = "mygame", storage = "memory" })
    local coins = store.slice({ key = "coins", default = { balance = 0 } })
    --- end
    return { store = store, coins = coins }
end
