-- The check of the naming manifest at start (N5). Yields. Lists the store names this instance
-- uses (the players' store of its context and of each tester override, and the world store) in
-- the manifest, through `manifestTransform` inside one conditional write, so two servers that
-- start together never lose a name. A main store of the context (players, world) that is new
-- while others of the same place are listed in the environment is a rename, and reported; in
-- production without `acknowledgedReset` equal to the data version nothing is written and the
-- answer is `Refused`, which fails the start (`bindPlayers`). The store of a tester override and
-- the first names of a place are additions: listed, never refused.
--
-- A store that cannot be reached is tried again (`MANIFEST_RETRY_SECONDS`); after the last try
-- the answer is `Unchecked`, reported, and the start goes on: the loads meet the same outage.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local ServiceTypes = require("../services/ServiceTypes")
local applyOverride = require("./applyOverride")
local buildName = require("./buildName")
local manifestTransform = require("./manifestTransform")
local nextBackoff = require("../../libraries/nextBackoff")
local safeRun = require("../../libraries/safeRun")

-- Every store name of the instance, and the main ones among them (players and world).
local function storesOf(context: NamingTypes.Context, isStudio: boolean): ({ string }, { string })
    local stores: { string } = {}
    local function add(store: string)
        if table.find(stores, store) == nil then
            table.insert(stores, store)
        end
    end
    local watched: { string } = {
        buildName(context, NamingFormat.PLAYER_KIND, nil, isStudio).store,
        buildName(context, NamingFormat.WORLD_KIND, nil, isStudio).store,
    }
    for _, store in watched do
        add(store)
    end
    local testers: { [number]: NamingTypes.Override } = context.testers or {}
    for _, override in testers do
        add(buildName(applyOverride(context, override), NamingFormat.PLAYER_KIND, nil, isStudio).store)
    end
    table.sort(stores)
    return stores, watched
end

local function checkManifest(
    services: ServiceTypes.Services,
    context: NamingTypes.Context,
    isStudio: boolean,
    acknowledgedReset: number?
): NamingTypes.ManifestSeen
    local stores, watched = storesOf(context, isStudio)
    local input: NamingTypes.ManifestInput = {
        environment = context.environment,
        stores = stores,
        watched = watched,
        acknowledged = acknowledgedReset == context.dataVersion,
    }
    local name = buildName(context, NamingFormat.MANIFEST_KIND, nil, isStudio)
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
        end
        local answered: NamingTypes.ManifestSeen? = seen
        if failure == nil and answered ~= nil then
            if answered.changed then
                local names = table.concat(input.stores, ", ")
                services.report.warn(
                    `the store names changed in {context.environment}: {names} were not in the manifest`
                        .. ` while others were (N5); {if answered.outcome == "Refused"
                            then "set acknowledgedReset to the data version to state the reset"
                            else "they are listed now"}`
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
