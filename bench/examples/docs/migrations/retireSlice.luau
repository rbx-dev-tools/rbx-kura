-- Migrations page: a slice the game no longer uses, retired so that its data is removed.
local Kura = require("../../../../src")

return function(store: Kura.Store)
    --- page
    -- The quests left the game. The next save of each player removes their data.
    store.retiredSlice({ key = "quests" })
    --- end
end
