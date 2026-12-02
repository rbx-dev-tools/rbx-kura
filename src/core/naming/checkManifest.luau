-- The check of the naming manifest at start (N5). Yields. Lists the store name of this instance in
-- the manifest, a fixed store whatever the store names, through `manifestTransform` inside one
-- conditional write, so two servers that start together never lose a name. A store name that is
-- new while others are listed for the same environment (Studio, the test world, live servers) is
-- a rename, and reported; on a live server without `acknowledgedReset` naming the new store name
-- nothing is written and the answer is `Refused`, which fails the start (`bindPlayersAsync`). Studio
-- and the test world list and report, never refuse: their names never stop a live server.
--
-- A store that cannot be reached is tried again (`MANIFEST_RETRY_SECONDS`); after the last try
-- the answer is `Unchecked`, reported, and the start goes on: the loads meet the same outage.
-- Studio without access to the data stores is no outage (A18): `noAccess` says so, with its own
-- warning, and the answer is `Unchecked` at once.
local ControlTypes = require("../control/ControlTypes")
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local ServiceTypes = require("../services/ServiceTypes")
local buildName = require("./buildName")
local manifestTransform = require("./manifestTransform")
local nextBackoff = require("../../libraries/nextBackoff")
local safeRun = require("../../libraries/safeRun")

local function checkManifest(
    services: ServiceTypes.Services,
    context: NamingTypes.Context,
    environment: ControlTypes.Environment,
    acknowledgedReset: string?,
    noAccess: ((message: string) -> string?)?
): NamingTypes.ManifestSeen
    -- The main store: every other store of the instance derives from its name.
    local stores = { buildName(context, NamingFormat.PLAYER_KIND, nil).store }
    local input: NamingTypes.ManifestInput = {
        environment = environment,
        stores = stores,
        watched = stores,
        acknowledged = acknowledgedReset == context.storeName,
    }
    local name = buildName(context, NamingFormat.MANIFEST_KIND, nil)
    local steps = NamingFormat.MANIFEST_RETRY_SECONDS
    local problem = "no answer"
    for attempt = 1, #steps + 1 do
        local seen: NamingTypes.ManifestSeen? = nil
        local transform: ServiceTypes.Transform = function(value: unknown, _: ServiceTypes.KeyInfo?)
            local manifest, outcome = manifestTransform(input, value)
            seen = outcome
            return manifest, nil, nil
        end
        local failure = safeRun(function()
            services.dataStores.get(name.store):UpdateAsync(name.key, transform)
        end)
        if failure ~= nil then
            problem = failure.message
            if noAccess ~= nil and noAccess(problem) ~= nil then
                return { outcome = "Unchecked", changed = false }
            end
        end
        local answered: NamingTypes.ManifestSeen? = seen
        if failure == nil and answered ~= nil then
            if answered.changed then
                local names = table.concat(input.stores, ", ")
                services.report.warn(
                    `the store name changed in {environment}: {names} was not in the manifest`
                        .. ` while others were (N5); {if answered.outcome == "Refused"
                            then `set acknowledgedReset = "{context.storeName}" to state the reset`
                            else "it is listed now"}`
                )
            end
            return answered
        end
        if attempt <= #steps then
            services.tasks.wait(
                nextBackoff(
                    steps,
                    NamingFormat.MANIFEST_RETRY_LAST_SECONDS,
                    attempt,
                    NamingFormat.MANIFEST_RETRY_JITTER,
                    services.random.next()
                )
            )
        end
    end
    services.report.warn(`the manifest of store names could not be read ({problem}): the names were not checked (N5)`)
    return { outcome = "Unchecked", changed = false }
end

return checkManifest
