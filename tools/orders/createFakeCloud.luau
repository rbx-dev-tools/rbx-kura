-- A fake of the Open Cloud data store entries, for the specs of the order tool: get, update with
-- an etag condition, and create, as the reference describes them (read 2026-12-02). A missing
-- entry answers 404, an update whose etag is not the entry's 409, a creation of an entry that
-- exists 400, a request without the right key 401. Values go through JSON, as on the service.
local CloudOrderTypes = require("./CloudOrderTypes")
local CloudTypes = require("../../bench/cloud/CloudTypes")
local createFakeTransport = require("../../bench/cloud/createFakeTransport")
local decodeJson = require("../../bench/cloud/decodeJson")
local entries = require("../../bench/cloud/entries")
local serde = require("@lune/serde")

-- The date of revision 0 of the fake, in seconds since the Unix epoch.
local FAKE_EPOCH_SECONDS = 1_800_000_000

local function respond(statusCode: number, body: unknown): CloudTypes.Response
    return { ok = statusCode == 200, statusCode = statusCode, body = serde.encode("json", body) }
end

local function createFakeCloud(apiKey: string): CloudOrderTypes.FakeCloud
    local revisions = 0
    local stored: { [string]: CloudOrderTypes.FakeEntry } = {}
    local function store(key: string, value: unknown, users: { string }, attributes: { [string]: unknown }?)
        revisions += 1
        -- Through JSON, as the service keeps it.
        local kept = decodeJson(serde.encode("json", { value = value }))
        stored[key] = {
            value = if kept then kept.value else nil,
            etag = `etag-{revisions}`,
            users = users,
            attributes = attributes,
        }
    end

    local serve: (request: CloudTypes.Request) -> CloudTypes.Response
    local fake = createFakeTransport(function(request: CloudTypes.Request): CloudTypes.Response
        return serve(request)
    end)
    local cloud: CloudOrderTypes.FakeCloud = {
        transport = fake.transport,
        requests = fake.requests,
        entries = stored,
        put = store,
    }

    local function readUsers(value: unknown): { string }
        local users: { string } = {}
        for _, user in entries(value) do
            if type(user) == "string" then
                table.insert(users, user)
            end
        end
        return users
    end

    local function readAttributes(value: unknown): { [string]: unknown }?
        if value == nil then
            return nil
        end
        local attributes: { [string]: unknown } = {}
        for name, attribute in entries(value) do
            attributes[tostring(name)] = attribute
        end
        return attributes
    end

    serve = function(request: CloudTypes.Request): CloudTypes.Response
        local intercept = cloud.intercept
        local intercepted = if intercept ~= nil then intercept(request) else nil
        if intercepted ~= nil then
            return intercepted
        elseif request.headers["x-api-key"] ~= apiKey then
            return respond(401, { code = "UNAUTHENTICATED", message = "Invalid API key" })
        end
        local key = string.match(request.url, "/entries/([^/?]+)$") or string.match(request.url, "/entries%?id=(.+)$")
        if key == nil then
            return respond(400, { code = "INVALID_ARGUMENT" })
        end
        local entry = cloud.entries[key]
        if request.method == "GET" then
            if entry == nil then
                return respond(404, { code = "NOT_FOUND" })
            end
            -- The stamp of the revision, one second a revision from a made-up date.
            local revision = tonumber(string.match(entry.etag, "(%d+)$")) or 0
            return respond(200, {
                revisionCreateTime = os.date("!%Y-%m-%dT%H:%M:%SZ", FAKE_EPOCH_SECONDS + revision),
                etag = entry.etag,
                state = "ACTIVE",
                value = entry.value,
                users = entry.users,
                attributes = entry.attributes,
                id = key,
            })
        end
        local body = decodeJson(request.body or "")
        if body == nil or body.value == nil then
            return respond(400, { code = "INVALID_ARGUMENT", message = "value is required" })
        end
        local beforeWrite = cloud.beforeWrite
        if beforeWrite ~= nil then
            beforeWrite(key)
        end
        entry = cloud.entries[key]
        if request.method == "PATCH" then
            if entry == nil then
                return respond(404, { code = "NOT_FOUND" })
            elseif body.etag ~= nil and body.etag ~= entry.etag then
                return respond(409, { code = "ABORTED", message = "etag mismatch" })
            end
        elseif request.method == "POST" then
            if entry ~= nil then
                return respond(400, { code = "INVALID_ARGUMENT", message = "the entry exists" })
            end
        else
            return respond(400, { code = "INVALID_ARGUMENT" })
        end
        store(key, body.value, readUsers(body.users), readAttributes(body.attributes))
        return respond(200, { etag = cloud.entries[key].etag })
    end

    return cloud
end

return createFakeCloud
