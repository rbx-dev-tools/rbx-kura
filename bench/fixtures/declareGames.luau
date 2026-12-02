-- Games whose declarations a game's spec checks with `checkDeclarations` (requirement A15): one
-- that declares well, and one per collision. Outside `src/`, as a game's own code is, so the
-- place of each declaration is a line of this file: `checkDeclarations.spec` finds those lines
-- by their text.
local KuraTypes = require("../../src/KuraTypes")

type Coins = { balance: number }
type Declare = (store: KuraTypes.Store) -> ()

local EMPTY: Coins = { balance = 0 }

local function earn(data: Coins, amount: number): (Coins?, number)
    return { balance = data.balance + amount }, amount
end

local function wallet(store: KuraTypes.Store): KuraTypes.Slice<Coins>
    return store.slice({ key = "coins", default = EMPTY })
end

local function shop(store: KuraTypes.Store)
    store.slice({ key = "coins", default = EMPTY })
end

local games: { [string]: Declare } = {
    fine = function(store: KuraTypes.Store)
        local coins = wallet(store)
        coins.operation({ name = "Coins.earn", run = earn })
    end,
    sliceTwice = function(store: KuraTypes.Store)
        wallet(store)
        shop(store)
    end,
    operationTwice = function(store: KuraTypes.Store)
        local coins = wallet(store)
        coins.operation({ name = "Coins.earn", run = earn })
        coins.operation({ name = "Coins.earn", run = earn })
    end,
    zoneName = function(store: KuraTypes.Store)
        store.slice({ key = "inbox", default = EMPTY })
    end,
}

return games
