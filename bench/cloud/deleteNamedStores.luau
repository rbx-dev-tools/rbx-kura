-- Deletes data stores of the test experience: the given names, and any other the experience lists
-- under `prefix` that `owns` says belongs to the run. A store that never existed (the task did not
-- get that far) is not an error. Returns the stores deleted and those that could not be.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local asTable = require("../../src/libraries/asTable")
local decodeJson = require("./decodeJson")
local entries = require("./entries")
local send = require("./send")

local function deleteNamedStores(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    expected: { string },
    prefix: string,
    owns: (name: string) -> boolean,
    encode: (text: string) -> string
): CloudTypes.Cleanup
    local headers: CloudTypes.Headers = { ["x-api-key"] = credentials.key }
    local stores = `{CloudFormat.CLOUD_V2}/universes/{credentials.universeId}/data-stores`

    local names = table.clone(expected)
    local filter = encode(`id.startsWith("{prefix}")`)
    local listing =
        send(transport, { url = `{stores}?maxPageSize=100&filter={filter}`, method = "GET", headers = headers }, true)
    local listed = if listing.ok then decodeJson(listing.body) else nil
    for _, entry in entries(if listed then listed.dataStores else nil) do
        local fields = asTable(entry)
        local id = if fields then fields.id else nil
        -- Only a store of this very run is ever deleted, whatever the listing answers.
        if typeof(id) == "string" and owns(id) and table.find(names, id) == nil then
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

return deleteNamedStores
