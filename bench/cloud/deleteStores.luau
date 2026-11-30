-- Deletes the data stores of one run: those the naming function gives for it, and any other the
-- experience lists under the run's prefix. A store that never existed (the task did not get that
-- far) is not an error. Returns the stores deleted and those that could not be.
local CloudTypes = require("./CloudTypes")
local RealFormat = require("../conformance/real/RealFormat")
local deleteNamedStores = require("./deleteNamedStores")
local parseStoreName = require("../conformance/real/parseStoreName")
local storeName = require("../conformance/real/storeName")

local function deleteStores(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    runId: string,
    encode: (text: string) -> string
): CloudTypes.Cleanup
    local names: { string } = {}
    for _, purpose in RealFormat.PURPOSES do
        table.insert(names, storeName(runId, purpose))
    end
    return deleteNamedStores(
        transport,
        credentials,
        names,
        `{RealFormat.STORE_PREFIX}_{runId}_`,
        function(name: string): boolean
            return parseStoreName(name) == runId
        end,
        encode
    )
end

return deleteStores
