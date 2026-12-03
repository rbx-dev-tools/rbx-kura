-- The switches module (design 11.6, requirement X1): features a game can turn off live, and the
-- pairs of versions a two-step rollout writes. Created before any player is loaded.
--
--   local switches = Switches.create(store, { defaults = { shop = true } })
--
-- It runs on the services of the instance (`Kura.internal.hostOf(store).services`), and reads the key
-- `switches` of the store `config.storeName`, or `<storeName>.switches` (`mygame.switches`) from
-- its naming, without the read cache, every SWITCH_POLL_SECONDS. In Studio the naming gives the
-- Studio store, never the production one (N3).
local Kura = require("./roblox_packages/Kura")
local SwitchFormat = require("./SwitchFormat")
local SwitchTypes = require("./SwitchTypes")
local runSwitches = require("./runSwitches")

local function createSwitches(store: Kura.Store, config: SwitchTypes.Config?): SwitchTypes.Switches
    local host = Kura.internal.hostOf(store)
    local services = host.services
    local switchStore = host.storeName(SwitchFormat.STORE_KIND, if config ~= nil then config.storeName else nil)
    return runSwitches(store, {
        read = function(): unknown
            return (services.dataStores.getFresh(switchStore, SwitchFormat.KEY))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    }, config)
end

return createSwitches
