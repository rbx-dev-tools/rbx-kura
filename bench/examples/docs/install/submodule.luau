-- Installation page: a game without pesde maps the folders of the repository in its Rojo project
-- and requires them by their paths.
local KuraEntry = require("../../../../src")
local ReceiptsEntry = require("../../../../modules/receipts")

return function()
    --- page
    local Kura = KuraEntry -- shown: local Kura = require(ServerStorage.Kura.src)
    local Receipts = ReceiptsEntry -- shown: local Receipts = require(ServerStorage.Kura.modules.receipts)
    --- end
    return Kura, Receipts
end
