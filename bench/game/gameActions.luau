-- The actions of the test game, by the name a turn or a scenario picks them with. `mint` and
-- `note` are only asked for by scenarios: a turn never draws them.
local GameContextTypes = require("./GameContextTypes")
local buyProduct = require("./buyProduct")
local depositCoins = require("./depositCoins")
local depositItem = require("./depositItem")
local dropItem = require("./dropItem")
local earn = require("./earn")
local giftCoins = require("./giftCoins")
local mintItem = require("./mintItem")
local pickUpItem = require("./pickUpItem")
local tradeItem = require("./tradeItem")
local useShared = require("./useShared")
local writeNote = require("./writeNote")

local gameActions: { [string]: GameContextTypes.Action } = {
    earn = earn,
    gift = giftCoins,
    trade = tradeItem,
    drop = dropItem,
    pickUp = pickUpItem,
    depositItem = depositItem,
    depositCoins = depositCoins,
    buy = buyProduct,
    mint = mintItem,
    note = writeNote,
    -- The shared values of the game (capability `shared`): only asked for by scenarios.
    shared = useShared,
}

return gameActions
