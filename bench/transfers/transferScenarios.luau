-- Every transfer scenario, in the order the sweep runs them and the documentation lists them.
local TransferTypes = require("./TransferTypes")
local dropReturns = require("./stories/dropReturns")
local dropThenDropperCrashes = require("./stories/dropThenDropperCrashes")
local giftThenCrash = require("./stories/giftThenCrash")
local inboxFlood = require("./stories/inboxFlood")
local lateRedelivery = require("./stories/lateRedelivery")
local outOfOrderDelivery = require("./stories/outOfOrderDelivery")
local parkedCredit = require("./stories/parkedCredit")
local purgeUnderLoad = require("./stories/purgeUnderLoad")
local transferSoup = require("./stories/transferSoup")

local transferScenarios: { TransferTypes.Scenario } = {
    giftThenCrash,
    lateRedelivery,
    inboxFlood,
    outOfOrderDelivery,
    parkedCredit,
    dropThenDropperCrashes,
    dropReturns,
    transferSoup,
    purgeUnderLoad,
}

return transferScenarios
