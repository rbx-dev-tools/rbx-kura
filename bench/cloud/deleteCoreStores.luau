-- Deletes the data stores of one run of the core suite: those its naming gives, and any other
-- the experience lists that the core's naming function built for that run. Returns the stores
-- deleted and those that could not be.
local CloudTypes = require("./CloudTypes")
local CoreRunFormat = require("../realcore/CoreRunFormat")
local NamingFormat = require("../../src/core/naming/NamingFormat")
local coreStoreNames = require("./coreStoreNames")
local deleteNamedStores = require("./deleteNamedStores")
local ownsCoreStore = require("./ownsCoreStore")

local function deleteCoreStores(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    runId: string,
    encode: (text: string) -> string
): CloudTypes.Cleanup
    return deleteNamedStores(
        transport,
        credentials,
        coreStoreNames(runId),
        CoreRunFormat.GAME .. NamingFormat.SEPARATOR,
        function(name: string): boolean
            return ownsCoreStore(name, runId)
        end,
        encode
    )
end

return deleteCoreStores
