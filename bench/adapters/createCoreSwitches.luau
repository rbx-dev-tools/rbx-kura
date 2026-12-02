-- The switches module of the core (design 11.6) on a server of the adapter, through its public
-- `createSwitches`: on the services of the instance, reading the key the tools write
-- (`setSwitch`, `rollOutCore`). A build with `rollout = "twoStep"` asks it which pair of versions
-- each slice is saved in. Every channel of value the adapter uses (gifts, deposits, pick-ups,
-- trades, the shop) is on by default, so the module changes nothing of how value moves on these
-- servers while its key names no channel.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ReceiptFormat = require("../../src/modules/receipts/ReceiptFormat")
local SwitchTypes = require("../../src/modules/switches/SwitchTypes")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local createSwitches = require("../../src/modules/switches/createSwitches")

local function createCoreSwitches(playerData: PlayerDataTypes.PlayerData): SwitchTypes.Switches
    local defaults: { [string]: boolean } = {
        [TransactionFormat.CHANNEL] = true,
        [ReceiptFormat.CHANNEL] = true,
    }
    for _, channel in CoreAdapterFormat.CHANNELS do
        defaults[channel] = true
    end
    return createSwitches(playerData, { defaults = defaults })
end

return createCoreSwitches
