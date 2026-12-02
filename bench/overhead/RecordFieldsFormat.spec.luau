-- The list of what the library stores in a record is exhaustive: a zone added to the code without
-- its entry fails here, and so does an entry for a zone the code no longer has.
local GamePassTypes = require("../../modules/gamePasses/GamePassTypes")
local RecordFieldsFormat = require("./RecordFieldsFormat")
local RecordFormat = require("../../src/core/record/RecordFormat")
local RecordsFormat = require("../../src/core/records/RecordsFormat")
local SharedFormat = require("../../modules/shared/SharedFormat")
local SpecTypes = require("../spec/SpecTypes")
local TestingFormat = require("../../src/testing/TestingFormat")
local asTable = require("../../src/libraries/asTable")
local buildWorst = require("./buildWorst")
local createDrops = require("../../modules/drops/createDrops")
local createGamePasses = require("../../modules/gamePasses/createGamePasses")
local createGifts = require("../../modules/gifts/createGifts")
local createInbox = require("../../modules/inbox/createInbox")
local createMarkersPlugin = require("../../src/core/operations/createMarkersPlugin")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createOrders = require("../../modules/orders/createOrders")
local createReceipts = require("../../modules/receipts/createReceipts")
local createShared = require("../../modules/shared/createShared")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local fs = require("@lune/fs")
local listSources = require("../libraries/listSources")
local playFresh = require("./playFresh")
local playHour = require("./playHour")
local watchPlugins = require("../../src/testing/watchPlugins")

local function listed(): { [string]: boolean }
    local paths: { [string]: boolean } = {}
    for _, field in RecordFieldsFormat.FIELDS do
        paths[field.path] = true
    end
    return paths
end

-- A zone as the list names it: a zone a module names per kind (`shared.guild`, or the bare prefix
-- a format declares) stands for all its kinds, as `shared.<kind>`.
local function asListed(zone: string): string
    local prefix = SharedFormat.ZONE_PREFIX
    return if string.sub(zone, 1, #prefix) == prefix then `{prefix}<kind>` else zone
end

-- Every zone name a `*Format.luau` of the library declares: a constant whose name says ZONE.
local function declaredZones(): { string }
    local zones: { string } = {}
    for _, root in { "src", "modules" } do
        for _, path in listSources(root) do
            if string.sub(path, -11) == "Format.luau" then
                for zone in string.gmatch(fs.readFile(path), '[%w_]*ZONE[%w_]*%s*=%s*"([^"]+)"') do
                    table.insert(zones, asListed(zone))
                end
            end
        end
    end
    return zones
end

-- The zones of every plug-in a module registers when a game turns every module on.
local function moduleZones(): { [string]: boolean }
    local world = createMemoryWorld()
    local store, plugins = watchPlugins(createStore({
        services = world.server("server-a"),
        storeName = "spec",
        kinds = { slot = {}, member = {} },
    }))
    local inbox = createInbox(store)
    local receipts = createReceipts(store)
    createOrders(store)
    createGifts(store, receipts, inbox)
    createDrops(store, inbox)
    createGamePasses(store, {
        passes = { vip = 1234567890 },
        check = function(_: number, _: number): GamePassTypes.Ownership
            return { owned = false, active = false }
        end,
    })
    createTransactions(store, {
        decisions = {
            update = function(_: string, _: (stored: unknown) -> unknown) end,
            remove = function(_: string) end,
            read = function(_: string): unknown
                return nil
            end,
        },
    })
    createShared(store, { kind = "guild", default = { bank = 0 } })
    local zones: { [string]: boolean } = {}
    for _, plugin in plugins do
        for _, zone in plugin.zones do
            zones[asListed(zone)] = true
        end
    end
    return zones
end

-- The zones of the plug-ins of the core, which register before `watchPlugins` can see them: the
-- markers (A26) and the records of a player (N7, N8), whose plug-in owns the two zones of its format.
local function coreZones(): { [string]: boolean }
    local zones: { [string]: boolean } = { [RecordsFormat.INDEX_ZONE] = true, [RecordsFormat.MEMBERS_ZONE] = true }
    for _, zone in createMarkersPlugin().zones do
        zones[zone] = true
    end
    return zones
end

local function metaKeys(value: unknown): { string }
    local record = asTable(value)
    local meta: { [unknown]: unknown } = (if record ~= nil then asTable(record.meta) else nil) or {}
    local keys: { string } = {}
    for key in meta do
        table.insert(keys, `meta.{tostring(key)}`)
    end
    return keys
end

return function(spec: SpecTypes.Spec)
    spec.test("every zone a format of the library declares has its entry", function(expect)
        local paths = listed()
        local zones = declaredZones()
        local zonesListed = 0
        for path in paths do
            local name = string.match(path, "^meta%.(.+)$")
            if name ~= nil and RecordFormat.CORE_FIELDS[name] == nil then
                zonesListed += 1
            end
        end
        expect.equal(#zones, zonesListed, "as many zones declared as listed")
        for _, zone in zones do
            expect.truthy(paths[`meta.{zone}`], `meta.{zone} is listed`)
        end
        for field in RecordFormat.CORE_FIELDS do
            expect.truthy(paths[`meta.{field}`], `meta.{field} is listed`)
        end
    end)

    spec.test("every plug-in zone is listed, and every listed zone is the core's or a plug-in's", function(expect)
        local paths = listed()
        local zones = moduleZones()
        for zone in coreZones() do
            zones[zone] = true
        end
        for zone in zones do
            expect.truthy(paths[`meta.{zone}`], `meta.{zone} is listed`)
        end
        for path in paths do
            local name = string.match(path, "^meta%.(.+)$")
            if name ~= nil then
                local core = RecordFormat.CORE_FIELDS[name] ~= nil
                    or name == RecordFormat.CLOCK_ZONE
                    or name == RecordFormat.FRESH_ZONE
                expect.truthy(core or zones[name], `{path} is still written by the library`)
            else
                expect.equal(path, "format", "the only field outside meta")
            end
        end
    end)

    spec.test("checkDeclarations knows every zone of a module (A15)", function(expect)
        local names: { [string]: boolean } = {}
        for _, owned in TestingFormat.MODULE_ZONES do
            names[owned.zone] = true
        end
        for _, owned in TestingFormat.MODULE_ZONE_PREFIXES do
            names[asListed(owned.prefix)] = true
        end
        for zone in moduleZones() do
            expect.truthy(names[zone], `{zone} is in TestingFormat.MODULE_ZONES or MODULE_ZONE_PREFIXES`)
        end
    end)

    spec.test("the page of the docs lists every field", function(expect)
        local page = fs.readFile("docs/concepts/sessions.md")
        for _, field in RecordFieldsFormat.FIELDS do
            local row = "| `" .. field.path .. "` |"
            expect.truthy(string.find(page, row, 1, true), `{field.path} in docs/concepts/sessions.md`)
        end
    end)

    spec.test("the records measured hold only listed fields", function(expect)
        local paths = listed()
        local typical = playHour()
        for _, value in { playFresh(), typical, buildWorst(typical, encodeRobloxJson) } do
            for _, path in metaKeys(value) do
                expect.truthy(paths[path], `{path} is listed`)
            end
            local record: { [unknown]: unknown } = asTable(value) or {}
            for key in record do
                expect.truthy(key == "data" or key == "meta" or key == "format", `{tostring(key)} at the top`)
            end
        end
    end)
end
