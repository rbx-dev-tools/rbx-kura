-- Studio and testing page: the check of a game's declarations. Requiring this file runs it; its
-- spec requires it.
--- page
local Inbox = require("../../../../modules/inbox") -- shown: local Inbox = require("../roblox_packages/Inbox")
local Kura = require("../../../../src") -- shown: local Kura = require("../roblox_packages/Kura")
local Receipts = require("../../../../modules/receipts") -- shown: local Receipts = require("../roblox_packages/Receipts")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")
local Testing = Kura.loadTesting()

-- Raises on the first collision: two slices with one key, two operations with one name, a slice
-- named like a zone of a module.
Testing.checkDeclarations(function(store)
    Receipts.create(store)
    Inbox.create(store)
    declareCoins(store)
end)
--- end

return true
