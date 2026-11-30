-- What the transactions module asks of the core (`TransactionTypes.Host`), given by the stand-in
-- host: every member is the stand-in's own, passed through. `steps` is the stand-in's
-- `standinSteps`, the one member the plug-in interface of the core does not have yet.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("../standin/StandinTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")

local function createTradeHost(standin: StandinTypes.Standin): TransactionTypes.Host
    local host = standin.host
    return {
        services = host.services,
        register = function(plugin: TransactionTypes.Plugin)
            host.register({
                name = plugin.name,
                zones = plugin.zones,
                merge = function(zone: string, stored: unknown, memory: unknown, save: InboxTypes.SaveContext): unknown
                    return plugin.merge(zone, stored, memory, { memory = save.memory })
                end,
                afterSave = function(
                    session: InboxTypes.Session,
                    outcome: InboxTypes.SaveOutcome,
                    seen: { [string]: unknown },
                    save: InboxTypes.SaveContext
                )
                    plugin.afterSave(session, outcome, seen, { memory = save.memory })
                end,
                resolveOnLoad = plugin.resolveOnLoad,
                exitBlocked = plugin.exitBlocked,
                beforeClose = plugin.beforeClose,
            })
        end,
        recordOf = host.recordOf,
        locate = host.locate,
        sessionOf = host.sessionOf,
        isHeld = host.isHeld,
        exitsOpen = host.exitsOpen,
        ended = host.ended,
        zone = host.zone,
        setZone = host.setZone,
        save = host.save,
        steps = function(
            session: TransactionTypes.Session,
            steps: { TransactionTypes.NamedStep },
            commit: boolean,
            _: string?
        ): TransactionTypes.Tried
            return standin.steps(session, steps, commit)
        end,
    }
end

return createTradeHost
