-- Studio and testing page: the check of a game's declarations. Requiring this file runs it; its
-- spec requires it.
--- page
local Kura = require("../../../../src") -- shown: local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../../../../src/testing") -- shown: local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")

-- Raises on the first collision: two slices with one key, two operations with one name, a slice
-- named like a zone of a module.
Testing.checkDeclarations(function(store)
    Kura.createReceipts(store)
    Kura.createInbox(store)
    declareCoins(store)
end)
--- end

return true
