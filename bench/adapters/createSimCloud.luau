-- The data store entries of Open Cloud over the simulated service, for the order tool of the
-- adapter of the core (`tools/orders`, capability `orders`): a read answers the value with the
-- version of the key as its etag, an update is written only while the key still holds that
-- version, and a creation only while the key holds nothing, each in one `UpdateAsync` of the tool's
-- machine. A call the service raises on (a fault of the run) answers 503, so the tool reports
-- `SaveFailed` and the adapter tries again with the same order id. Bodies go through JSON, as on
-- the service. The answers are those of `tools/orders/createFakeCloud`, which the specs of the tool
-- run against.
local CloudOrderFormat = require("../../tools/orders/CloudOrderFormat")
local CloudTypes = require("../cloud/CloudTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local WorldTypes = require("../sim/WorldTypes")
local decodeJson = require("../cloud/decodeJson")
local entries = require("../cloud/entries")
local serde = require("@lune/serde")

local function respond(statusCode: number, body: unknown): CloudTypes.Response
    return { ok = statusCode == 200, statusCode = statusCode, body = serde.encode("json", body) }
end

-- The user ids an update sends back, from the `users/<id>` names of its body.
local function readUserIds(users: unknown): { number }
    local userIds: { number } = {}
    for _, user in entries(users) do
        local digits = if type(user) == "string"
            then string.match(user, `^{CloudOrderFormat.USER_PREFIX}(%d+)$`)
            else nil
        local userId = if digits ~= nil then tonumber(digits) else nil
        if userId ~= nil then
            table.insert(userIds, userId)
        end
    end
    return userIds
end

local function readMetadata(attributes: unknown): { [string]: unknown }?
    local metadata: { [string]: unknown } = {}
    for name, attribute in entries(attributes) do
        if type(name) == "string" then
            metadata[name] = attribute
        end
    end
    return if next(metadata) ~= nil then metadata else nil
end

local function createSimCloud(server: WorldTypes.Server): CloudTypes.Transport
    local function serve(request: CloudTypes.Request): CloudTypes.Response
        local found: string?, named: string? = string.match(request.url, "/data%-stores/([^/]+)/entries/([^/?]+)$")
        local creating = false
        if found == nil then
            found, named = string.match(request.url, "/data%-stores/([^/]+)/entries%?id=(.+)$")
            creating = true
        end
        if found == nil or named == nil then
            return respond(400, { code = "INVALID_ARGUMENT" })
        end
        local store: string = found or ""
        local key: string = named or ""
        if request.method == "GET" then
            local read, value: unknown, info: DataStoreTypes.KeyInfo? = pcall(server.getFresh, store, key)
            if not read then
                return respond(503, { code = "UNAVAILABLE" })
            elseif value == nil or info == nil then
                return respond(404, { code = "NOT_FOUND" })
            end
            local users: { string } = {}
            for _, userId in info:GetUserIds() do
                table.insert(users, CloudOrderFormat.USER_PREFIX .. string.format("%d", userId))
            end
            return respond(200, {
                revisionCreateTime = os.date("!%Y-%m-%dT%H:%M:%SZ", info.UpdatedTime // 1000),
                etag = info.Version,
                state = "ACTIVE",
                value = value,
                users = users,
                attributes = info:GetMetadata(),
                id = key,
            })
        end
        local body = decodeJson(request.body or "")
        if body == nil or body.value == nil then
            return respond(400, { code = "INVALID_ARGUMENT", message = "value is required" })
        end
        local etag = body.etag
        local refusal: number? = nil
        local written = pcall(function()
            server.getDataStore(store):UpdateAsync(key, function(current: unknown, info: DataStoreTypes.KeyInfo?)
                if creating and current ~= nil then
                    refusal = 400
                    return nil
                elseif not creating and (current == nil or info == nil) then
                    refusal = 404
                    return nil
                elseif not creating and info ~= nil and info.Version ~= etag then
                    refusal = 409
                    return nil
                end
                refusal = nil
                return body.value, readUserIds(body.users), readMetadata(body.attributes)
            end)
        end)
        if not written then
            return respond(503, { code = "UNAVAILABLE" })
        elseif refusal ~= nil then
            return respond(refusal, { code = "ABORTED" })
        end
        return respond(200, {})
    end

    return {
        request = serve,
        wait = function(seconds: number)
            server.sleep(seconds)
        end,
        clock = server.clock.clock,
    }
end

return createSimCloud
