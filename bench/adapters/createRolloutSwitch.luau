-- The `rolloutSwitch` of a server of the adapter (requirement S3, design 30.5), as a game would
-- feed it: one key of a store holds `{ [pair]: boolean }`, written by the tool (`rollOutCore`). The
-- server reads it without the read cache every POLL seconds, sooner after a failure, and answers
-- nil before the first read and once the last one is older than STALE seconds.
local NamingTypes = require("../../src/core/naming/NamingTypes")
local RolloutFormat = require("./RolloutFormat")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local asTable = require("../../src/libraries/asTable")
local buildName = require("../../src/core/naming/buildName")

local function createRolloutSwitch(
    services: ServiceTypes.Services,
    naming: NamingTypes.Context
): (name: string) -> boolean?
    local store = buildName(naming, RolloutFormat.STORE_KIND, nil, false).store
    local values: { [unknown]: unknown }? = nil
    local readAt = 0

    services.tasks.spawn(function()
        while true do
            local sent = services.clocks.clock()
            local ok, stored = pcall(function(): unknown
                return (services.dataStores.getFresh(store, RolloutFormat.KEY))
            end)
            if ok then
                values = asTable(stored) or {}
                readAt = sent
            end
            services.tasks.wait(if ok then RolloutFormat.POLL_SECONDS else RolloutFormat.RETRY_SECONDS)
        end
    end)

    return function(name: string): boolean?
        if values == nil or services.clocks.clock() - readAt >= RolloutFormat.STALE_SECONDS then
            return nil
        end
        return values[name] == true
    end
end

return createRolloutSwitch
