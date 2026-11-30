local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local createFakeTransport = require("./createFakeTransport")
local deleteStores = require("./deleteStores")
local serde = require("@lune/serde")

local CREDENTIALS: CloudTypes.Credentials = { key = "made-up-key", universeId = "1234567890", placeId = "9876543210" }
local RUN = "gh-1234567890-1"
local STORES = "https://apis.roblox.com/cloud/v2/universes/1234567890/data-stores"

local function encode(text: string): string
    return (string.gsub(text, '"', "%%22"))
end

local function listing(ids: { string }): CloudTypes.Response
    local stores = {}
    for _, id in ids do
        table.insert(stores, { id = id, path = `universes/1234567890/data-stores/{id}` })
    end
    return { ok = true, statusCode = 200, body = serde.encode("json", { dataStores = stores }) }
end

return function(spec: SpecTypes.Spec)
    spec.test("the stores of the run are deleted, and only those", function(expect)
        local deleted: { string } = {}
        local fake = createFakeTransport(function(request)
            if request.method == "GET" then
                expect.equal(
                    request.url,
                    `{STORES}?maxPageSize=100&filter=id.startsWith(%22rbxpd-ci_gh-1234567890-1_%22)`,
                    "listed by the run's prefix"
                )
                return listing({ "rbxpd-ci_gh-1234567890-1_cases", "rbxpd-ci_gh-1234567890-2_cases", "PlayerData" })
            end
            expect.equal(request.method, "DELETE")
            expect.equal(request.headers["x-api-key"], "made-up-key")
            table.insert(deleted, request.url)
            return { ok = true, statusCode = 200, body = "{}" }
        end)
        local cleanup = deleteStores(fake.transport, CREDENTIALS, RUN, encode)

        expect.equal(deleted, {
            `{STORES}/rbxpd-ci_gh-1234567890-1_cases`,
            `{STORES}/rbxpd-ci_gh-1234567890-1_probes`,
        }, "another run's store and a game's store are never touched")
        expect.equal(cleanup.deleted, { "rbxpd-ci_gh-1234567890-1_cases", "rbxpd-ci_gh-1234567890-1_probes" })
        expect.equal(cleanup.failed, {})
    end)

    spec.test("a store that never existed is not a failure; a refused deletion is", function(expect)
        local fake = createFakeTransport(function(request)
            if request.method == "GET" then
                return { ok = false, statusCode = 400, body = "bad filter" }
            elseif string.find(request.url, "_cases", 1, true) then
                return { ok = false, statusCode = 404, body = "not found" }
            end
            return { ok = false, statusCode = 403, body = "no permission" }
        end)
        local cleanup = deleteStores(fake.transport, CREDENTIALS, RUN, encode)
        expect.equal(cleanup.deleted, {})
        expect.equal(cleanup.failed, { "rbxpd-ci_gh-1234567890-1_probes" })
    end)
end
