-- Saves a place file as a new version of the test place and returns that version, or nil and why.
-- The version is saved, not published: the task runs on that exact version, and nothing changes for
-- anyone who would join the place.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local decodeJson = require("./decodeJson")
local send = require("./send")

local function publishPlace(
    transport: CloudTypes.Transport,
    credentials: CloudTypes.Credentials,
    place: string
): (string?, string?)
    local response = send(transport, {
        url = `{CloudFormat.UNIVERSES_V1}/{credentials.universeId}/places/{credentials.placeId}/versions?versionType=Saved`,
        method = "POST",
        headers = { ["x-api-key"] = credentials.key, ["Content-Type"] = "application/octet-stream" },
        body = place,
    }, true)
    if not response.ok then
        return nil, `saving the place was refused: HTTP {response.statusCode} {response.body}`
    end
    local fields = decodeJson(response.body)
    local version = if fields then fields.versionNumber else nil
    if typeof(version) == "number" then
        return string.format("%d", version), nil
    elseif typeof(version) == "string" and string.match(version, "^%d+$") ~= nil then
        return version, nil
    end
    return nil, "the answer to saving the place names no version"
end

return publishPlace
