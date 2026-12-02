-- Modules page: a module is a package of its own, turned on by creating it on the store before any
-- player is loaded. The spec hands in the core and the module as a game requires them.
local DocsTypes = require("../DocsTypes")

return function(library: DocsTypes.Library, receiptsModule: DocsTypes.ReceiptsModule)
    --- page
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)
    local Receipts = receiptsModule -- shown: local Receipts = require(ServerStorage.Packages.Receipts)

    local store = Kura.createStore({ storeName = "mygame" })
    local receipts = Receipts.create(store) -- the receipts module is on for this store
    --- end
    return store, receipts
end
