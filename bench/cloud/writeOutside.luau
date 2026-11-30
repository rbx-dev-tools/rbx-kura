-- Writes `{ n = count }` to one key of the run's measurement store through Open Cloud: a write the
-- Roblox server did not make, which is what the cache and the rerun measurements need. Returns
-- whether the service took it.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local serde = require("@lune/serde")

local function writeOutside(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    store: string,
    key: string,
    count: number
): boolean
    local entry = `universes/{credentials.universeId}/data-stores/{store}/entries/{key}`
    local response = transport.request({
        url = `{CloudFormat.CLOUD_V2}/{entry}?allowMissing=true`,
        method = "PATCH",
        headers = { ["x-api-key"] = credentials.key, ["Content-Type"] = "application/json" },
        body = serde.encode("json", { value = { n = count } }),
    })
    return response.ok
end

return writeOutside
