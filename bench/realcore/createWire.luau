-- The ports of a server with a hand on its data store calls, key by key. It is how a task plays,
-- on a real server, the failures the simulation injects from outside:
--
--   cut            every call on the key raises and nothing is sent: for the data store, the
--                  server has crashed or frozen, whatever its threads still do
--   landThenRaise  the write is sent and lands, then the call raises
--   hold           the call is kept back for some seconds, then sent
--
-- The ports are where the core takes every service from, so the core runs unchanged behind them,
-- and the same wire works over the real engine and over a simulated server.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")

local function createWire(services: ServiceTypes.Services): CoreRunTypes.Wire
    local cut: { [string]: boolean } = {}
    local plans: { [string]: { CoreRunTypes.WireStep } } = {}
    local raised: { [string]: number } = {}
    local ports: { [string]: ServiceTypes.DataStore } = {}

    local function get(name: string): ServiceTypes.DataStore
        local known = ports[name]
        if known ~= nil then
            return known
        end
        local inner = services.dataStores.get(name)
        local port: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                local path = `{name}/{key}`
                if cut[path] then
                    error(CoreRunFormat.CUT_ERROR, 0)
                end
                local plan = plans[path]
                local step: CoreRunTypes.WireStep? = nil
                if plan ~= nil and #plan > 0 then
                    step = table.remove(plan, 1)
                end
                if step ~= nil and step.kind == "hold" then
                    services.tasks.wait(step.seconds)
                end
                local value, info = inner:UpdateAsync(key, transform)
                if step ~= nil and step.kind == "landThenRaise" then
                    raised[path] = (raised[path] or 0) + 1
                    error(CoreRunFormat.LANDED_ERROR, 0)
                end
                return value, info
            end,
            SetAsync = function(_, key: string, value: unknown): string
                return inner:SetAsync(key, value)
            end,
            -- The decision key of a trade, removed by its coordinator (design 11.4).
            RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                if cut[`{name}/{key}`] then
                    error(CoreRunFormat.CUT_ERROR, 0)
                end
                local remove = inner.RemoveAsync
                if remove == nil then
                    error("the data store port of this server has no RemoveAsync", 0)
                end
                return remove(inner, key)
            end,
        }
        ports[name] = port
        return port
    end

    return {
        services = {
            dataStores = {
                get = get,
                getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
                    if cut[`{name}/{key}`] then
                        error(CoreRunFormat.CUT_ERROR, 0)
                    end
                    return services.dataStores.getFresh(name, key)
                end,
                -- The versions of a key, for the restore of the support tools (requirement X2).
                listVersions = services.dataStores.listVersions,
                versionAt = services.dataStores.versionAt,
            },
            clocks = services.clocks,
            tasks = services.tasks,
            server = services.server,
            random = services.random,
            report = services.report,
            players = services.players,
            messaging = services.messaging,
            budget = services.budget,
        },
        cut = function(store: string, key: string, isCut: boolean)
            cut[`{store}/{key}`] = isCut
        end,
        plan = function(store: string, key: string, steps: { CoreRunTypes.WireStep })
            plans[`{store}/{key}`] = table.clone(steps)
        end,
        raised = function(store: string, key: string): number
            return raised[`{store}/{key}`] or 0
        end,
    }
end

return createWire
