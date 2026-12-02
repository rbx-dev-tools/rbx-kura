local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local coreStoreNames = require("./coreStoreNames")
local createFakeTransport = require("./createFakeTransport")
local deleteCoreStores = require("./deleteCoreStores")
local serde = require("@lune/serde")

local CREDENTIALS: CloudTypes.Credentials = { key = "made-up-key", universeId = "1234567890", placeId = "9876543210" }
local RUN = "gh-1234567890-1"
local STORES = "https://apis.roblox.com/cloud/v2/universes/1234567890/data-stores"
local OWN = {
    "rbxpd-ci.player.test.v1.rgh-1234567890-1",
    "rbxpd-ci.world.test.v1.rgh-1234567890-1",
    "rbxpd-ci.sync.test.v1.rgh-1234567890-1",
    "rbxpd-ci.shared-ctr.test.v1.rgh-1234567890-1",
    "rbxpd-ci.decisions.test.v1.rgh-1234567890-1",
}

local function encode(text: string): string
    return (string.gsub(text, '"', "%%22"))
end

local function listing(ids: { string }): CloudTypes.Response
    local stores = {}
    for _, id in ids do
        table.insert(stores, { id = id })
    end
    return { ok = true, statusCode = 200, body = serde.encode("json", { dataStores = stores }) }
end

return function(spec: SpecTypes.Spec)
    spec.test("the stores of a run come out of the naming function of the core", function(expect)
        expect.equal(coreStoreNames(RUN), OWN)
        for _, name in coreStoreNames("gh-1234567890123-10") do
            expect.truthy(#name <= 50, `{name} fits in a data store name`)
        end
    end)

    spec.test("the stores of the run are deleted, and only those", function(expect)
        local deleted: { string } = {}
        local fake = createFakeTransport(function(request)
            if request.method == "GET" then
                expect.equal(request.url, `{STORES}?maxPageSize=100&filter=id.startsWith(%22rbxpd-ci.%22)`)
                return listing({
                    OWN[1],
                    "rbxpd-ci.quarantine.test.v1.rgh-1234567890-1",
                    "rbxpd-ci.player.test.v1.rgh-1234567890-2",
                    "rbxpd-ci.player.prod.v1",
                    "rbxpd-ci.player.test.v1",
                    "othergame.player.test.v1.rgh-1234567890-1",
                    "rbxpd-ci_gh-1234567890-1_cases",
                    "PlayerData",
                })
            end
            expect.equal(request.method, "DELETE")
            expect.equal(request.headers["x-api-key"], "made-up-key")
            table.insert(deleted, request.url)
            return { ok = true, statusCode = 200, body = "{}" }
        end)
        local cleanup = deleteCoreStores(fake.transport, CREDENTIALS, RUN, encode)

        expect.equal(deleted, {
            `{STORES}/{OWN[1]}`,
            `{STORES}/{OWN[2]}`,
            `{STORES}/{OWN[3]}`,
            `{STORES}/{OWN[4]}`,
            `{STORES}/{OWN[5]}`,
            `{STORES}/rbxpd-ci.quarantine.test.v1.rgh-1234567890-1`,
        }, "another run, another environment, another game and the other suite are never touched")
        expect.equal(#cleanup.deleted, 6)
        expect.equal(cleanup.failed, {})
    end)

    spec.test("a store that never existed is not a failure; a refused deletion is", function(expect)
        local fake = createFakeTransport(function(request)
            if request.method == "GET" then
                return { ok = false, statusCode = 400, body = "bad filter" }
            elseif string.find(request.url, ".sync.", 1, true) then
                return { ok = false, statusCode = 403, body = "no permission" }
            end
            return { ok = false, statusCode = 404, body = "not found" }
        end)
        local cleanup = deleteCoreStores(fake.transport, CREDENTIALS, RUN, encode)
        expect.equal(cleanup.deleted, {})
        expect.equal(cleanup.failed, { OWN[3] })
    end)
end
