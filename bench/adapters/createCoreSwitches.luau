-- The switches module of the core (design 11.6) on a server whose build writes in two steps
-- (`rollout = "twoStep"`, design 30.5): the save of each slice asks it which pair of versions is
-- switched on. The key is written by the tool `rollOutCore` only. Every channel of value the
-- adapter uses (gifts, deposits, pick-ups, trades, the shop) is on by default, so the module
-- changes nothing of how value moves on these servers while its key names no channel.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ReceiptFormat = require("../../src/modules/receipts/ReceiptFormat")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SwitchFormat = require("../../src/modules/switches/SwitchFormat")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local buildName = require("../../src/core/naming/buildName")
local createSwitches = require("../../src/modules/switches/createSwitches")

local function createCoreSwitches(
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    naming: NamingTypes.Context
)
    local defaults: { [string]: boolean } = {
        [TransactionFormat.CHANNEL] = true,
        [ReceiptFormat.CHANNEL] = true,
    }
    for _, channel in CoreAdapterFormat.CHANNELS do
        defaults[channel] = true
    end
    local store = buildName(naming, SwitchFormat.STORE_KIND, nil, false).store
    createSwitches(playerData, {
        read = function(): unknown
            return (services.dataStores.getFresh(store, SwitchFormat.KEY))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    }, { defaults = defaults })
end

return createCoreSwitches
