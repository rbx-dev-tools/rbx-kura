-- The switches module (design 11.6, requirement X1): features a game can turn off live, and the
-- pairs of versions a two-step rollout writes. Created before any player is loaded.
--
--   local switches = PlayerData.createSwitches(playerData, { defaults = { shop = true } })
--
-- It runs on the services of the instance (`playerData.host.services`), and reads the key
-- `switches` of the store its naming gives the kind `switches` (`mygame.switches.prod.v1`) without
-- the read cache, every SWITCH_POLL_SECONDS. In Studio the naming gives the Studio store, never
-- the production one (N3).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SwitchFormat = require("./SwitchFormat")
local SwitchTypes = require("./SwitchTypes")
local runSwitches = require("./runSwitches")

local function createSwitches(playerData: PlayerDataTypes.PlayerData, config: SwitchTypes.Config?): SwitchTypes.Switches
    local host = playerData.host
    local services = host.services
    local store = host.storeName(SwitchFormat.STORE_KIND)
    return runSwitches(playerData, {
        read = function(): unknown
            return (services.dataStores.getFresh(store, SwitchFormat.KEY))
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
