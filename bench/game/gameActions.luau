-- The actions of the test game, by the name a turn or a scenario picks them with.
local GameContextTypes = require("./GameContextTypes")
local buyProduct = require("./buyProduct")
local depositCoins = require("./depositCoins")
local depositItem = require("./depositItem")
local dropItem = require("./dropItem")
local earn = require("./earn")
local giftCoins = require("./giftCoins")
local pickUpItem = require("./pickUpItem")

local gameActions: { [string]: GameContextTypes.Action } = {
    earn = earn,
    gift = giftCoins,
    drop = dropItem,
    pickUp = pickUpItem,
    depositItem = depositItem,
    depositCoins = depositCoins,
    buy = buyProduct,
}

return gameActions
