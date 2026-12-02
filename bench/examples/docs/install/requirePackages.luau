-- Installation page: a server script requires the core and a module by the aliases of its
-- `pesde.toml`, from ServerStorage. The spec hands in both as the script finds them.
local DocsTypes = require("../DocsTypes")

return function(library: DocsTypes.Library, receiptsModule: DocsTypes.ReceiptsModule)
    --- page
    local _ServerStorage = nil -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)
    local Receipts = receiptsModule -- shown: local Receipts = require(ServerStorage.Packages.Receipts)

    local store = Kura.createStore({ storeName = "mygame" })
    local receipts = Receipts.create(store)
    --- end
    return store, receipts
end
