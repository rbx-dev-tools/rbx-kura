-- The switches module of the core (design 11.6) on a server of the adapter, through its public
-- `createSwitches`: on the services of the instance, reading the key the tools write
-- (`setSwitch`, `rollOutCore`). A build with `rollout = "twoStep"` asks it which pair of versions
-- each slice is saved in. Every channel of value the adapter uses (gifts, deposits, pick-ups,
-- trades, the shop) is on by default, so the module changes nothing of how value moves on these
-- servers while its key names no channel.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local KuraTypes = require("../../src/KuraTypes")
local ReceiptFormat = require("../../modules/receipts/ReceiptFormat")
local SwitchTypes = require("../../modules/switches/SwitchTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local createSwitches = require("../../modules/switches/createSwitches")

local function createCoreSwitches(store: KuraTypes.Store): SwitchTypes.Switches
    local defaults: { [string]: boolean } = {
        [TransactionFormat.CHANNEL] = true,
        [ReceiptFormat.CHANNEL] = true,
    }
    for _, channel in CoreAdapterFormat.CHANNELS do
        defaults[channel] = true
    end
    return createSwitches(store, { defaults = defaults })
end

return createCoreSwitches
