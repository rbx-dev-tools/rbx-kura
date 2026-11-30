-- Deletes the data stores of one run: those the naming function gives for it, and any other the
-- experience lists under the run's prefix. A store that never existed (the task did not get that
-- far) is not an error. Returns the stores deleted and those that could not be.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local RealFormat = require("../conformance/real/RealFormat")
local asTable = require("../../src/libraries/asTable")
local decodeJson = require("./decodeJson")
local entries = require("./entries")
local parseStoreName = require("../conformance/real/parseStoreName")
local send = require("./send")
local storeName = require("../conformance/real/storeName")

local function deleteStores(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    runId: string,
    encode: (text: string) -> string
): CloudTypes.Cleanup
    local headers: CloudTypes.Headers = { ["x-api-key"] = credentials.key }
    local stores = `{CloudFormat.CLOUD_V2}/universes/{credentials.universeId}/data-stores`

    local names: { string } = {}
    for _, purpose in RealFormat.PURPOSES do
        table.insert(names, storeName(runId, purpose))
    end
    local filter = encode(`id.startsWith("{RealFormat.STORE_PREFIX}_{runId}_")`)
    local listing =
        send(transport, { url = `{stores}?maxPageSize=100&filter={filter}`, method = "GET", headers = headers }, true)
    local listed = if listing.ok then decodeJson(listing.body) else nil
    for _, entry in entries(if listed then listed.dataStores else nil) do
        local fields = asTable(entry)
        local id = if fields then fields.id else nil
        -- Only a store of this very run is ever deleted, whatever the listing answers.
        if typeof(id) == "string" and parseStoreName(id) == runId and table.find(names, id) == nil then
            table.insert(names, id)
        end
    end

    local cleanup: CloudTypes.Cleanup = { deleted = {}, failed = {} }
    for _, name in names do
        local response = send(transport, { url = `{stores}/{name}`, method = "DELETE", headers = headers }, true)
        if response.ok then
            table.insert(cleanup.deleted, name)
        elseif response.statusCode ~= 404 then
            table.insert(cleanup.failed, name)
        end
    end
    return cleanup
end

return deleteStores
