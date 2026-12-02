-- The graph a game loads (requirement A8): every file the main entry `init.luau` requires,
-- directly or not, read from the sources. No module is in it: each is a package of its own
-- (`modules/`), which reaches the core through this entry. The memory world and the rest of
-- `testing/` stay out of it too, but for `loadTesting`, which loads them when a game's spec calls it.
local Audit = require("../modules/audit")
local Drops = require("../modules/drops")
local GamePasses = require("../modules/gamePasses")
local Gifts = require("../modules/gifts")
local Inbox = require("../modules/inbox")
local Kura = require("../src")
local Orders = require("../modules/orders")
local PlayerText = require("../modules/playerText")
local RateLimit = require("../modules/rateLimit")
local Receipts = require("../modules/receipts")
local Shared = require("../modules/shared")
local SpecTypes = require("../bench/spec/SpecTypes")
local Switches = require("../modules/switches")
local Transactions = require("../modules/transactions")
local findGlobalReads = require("../bench/libraries/findGlobalReads")
local fs = require("@lune/fs")
local listSources = require("../bench/libraries/listSources")
local requireGraph = require("../bench/libraries/requireGraph")
local testing = require("./testing")

-- The Roblox globals only `findRobloxEngine` may name (design 3.1).
local ROBLOX_GLOBALS = { "game", "Instance", "Enum", "workspace", "script" }
local ENGINE_FILE = "src/core/services/findRobloxEngine.luau"
local LOAD_TESTING = "src/core/store/loadTesting.luau"
-- The types of the entry `testing/`, which the main entry names (a file that returns nil, loads nothing).
local TESTING_TYPES = "src/testing/TestingTypes.luau"

local MODULES = {
    "audit",
    "drops",
    "gamePasses",
    "gifts",
    "inbox",
    "orders",
    "playerText",
    "rateLimit",
    "receipts",
    "shared",
    "switches",
    "transactions",
}

local function graphOf(entry: string): { [string]: boolean }
    return requireGraph({ entry }).files
end

type Coins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("only findRobloxEngine names a Roblox global", function(expect)
        local named = findGlobalReads(fs.readFile(ENGINE_FILE), ROBLOX_GLOBALS)
        expect.truthy(#named > 0, "the scan finds the globals of findRobloxEngine")
        for _, root in { "src", "modules" } do
            for _, file in listSources(root) do
                if file ~= ENGINE_FILE then
                    for _, read in findGlobalReads(fs.readFile(file), ROBLOX_GLOBALS) do
                        expect.truthy(false, `{file}:{read.line} names the Roblox global {read.name}`)
                    end
                end
            end
        end
    end)

    spec.test("the main entry loads the core, no module, and testing/ only through loadTesting", function(expect)
        local graph = requireGraph({ "src/init.luau" })
        expect.truthy(graph.files["src/core/store/createStore.luau"], "the core is read")
        for file in graph.files do
            expect.equal(string.find(file, "^modules/"), nil, `{file} is a module in the graph of the core`)
            if string.find(file, "^src/testing/") ~= nil and file ~= TESTING_TYPES then
                local by = graph.requiredBy[file] or ""
                local inside = string.find(by, "^src/testing/") ~= nil or by == LOAD_TESTING
                expect.truthy(inside, `{file} is loaded by {by}, not through loadTesting`)
            end
        end
        expect.equal(graph.requiredBy["src/testing/init.luau"], LOAD_TESTING, "loadTesting loads the entry")
    end)

    spec.test("the main entry gives the core, and each module entry gives create", function(expect)
        local given: { [string]: unknown } = {
            createStore = Kura.createStore,
            createRobloxServices = Kura.createRobloxServices,
            bindPlayersAsync = Kura.bindPlayersAsync,
            perItem = Kura.perItem,
            createRobloxTextFilter = Kura.createRobloxTextFilter,
            erasurePatterns = Kura.erasurePatterns,
            readPagesAsync = Kura.readPagesAsync,
            loadTesting = Kura.loadTesting,
            readRecord = Kura.plugin.readRecord,
        }
        for name, value in given do
            expect.equal(type(value), "function", name)
        end
        expect.equal(type(Kura.serializers.record), "function", "the serializers")
        expect.equal(Kura.loadTesting(), testing, "loadTesting gives the entry testing/")
        for _, module in MODULES do
            local graph = graphOf(`modules/{module}/init.luau`)
            expect.truthy(graph["src/init.luau"], `the module {module} reaches the core through its entry`)
        end
        local creates: { [string]: unknown } = {
            audit = Audit.create,
            drops = Drops.create,
            gamePasses = GamePasses.create,
            gifts = Gifts.create,
            inbox = Inbox.create,
            orders = Orders.create,
            playerText = PlayerText.create,
            rateLimit = RateLimit.create,
            receipts = Receipts.create,
            shared = Shared.create,
            switches = Switches.create,
            transactions = Transactions.create,
        }
        for _, module in MODULES do
            expect.equal(type(creates[module]), "function", `{module}.create`)
        end
        expect.equal(type(Inbox.sweepOutboxAsync), "function", "the tool of the inbox")
        expect.equal(type(Transactions.sweepTransactionsAsync), "function", "the tool of the transactions")
        expect.equal(type(Audit.createAnalyticsSink), "function", "the sink of the audit")
    end)

    spec.test("the entry testing/ gives the memory world and checkDeclarations", function(expect)
        expect.truthy(graphOf("src/testing/init.luau")["src/testing/createMemoryWorld.luau"], "its memory world")
        expect.equal(type(testing.checkDeclarations), "function")
        expect.equal(type(testing.createMemoryWorld), "function")
        local world = testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("server-a"), storeName = "spec" })
        local notes = store.slice({ key = "notes", default = { text = "" } })
        expect.truthy(store.loadAsync(1234567890).ok, "a game's spec loads a record in the memory world")
        expect.equal(store.read(1234567890, notes), { text = "" })
    end)

    spec.test("a game writes its own stores with the port types of the main entry alone", function(expect)
        local world = testing.createMemoryWorld()
        local services: Kura.Services = world.server("server-a")
        local inner: Kura.DataStores = services.dataStores
        local writes = 0
        -- A store that counts the writes of the records, typed by the entry, never by core/.
        local function counted(dataStore: Kura.DataStore): Kura.DataStore
            return {
                UpdateAsync = function(_: Kura.DataStore, key: string, transform: Kura.Transform)
                    writes += 1
                    return dataStore:UpdateAsync(key, function(value: unknown, info: Kura.KeyInfo?)
                        return transform(value, info)
                    end)
                end,
                SetAsync = function(_: Kura.DataStore, key: string, value: unknown): string
                    return dataStore:SetAsync(key, value)
                end,
                RemoveAsync = dataStore.RemoveAsync,
            }
        end
        local stores: Kura.DataStores = {
            get = function(name: string): Kura.DataStore
                return counted(inner.get(name))
            end,
            getFresh = inner.getFresh,
        }
        services.dataStores = stores
        local store = Kura.createStore({ services = services, storeName = "spec" })
        store.slice({ key = "notes", default = { text = "" } })
        expect.truthy(store.loadAsync(1234567890).ok, "loaded through the game's stores")
        expect.equal(store.saveAsync(1234567890), "Saved")
        expect.truthy(writes >= 2, "the acquisition and the save went through the game's store")
    end)

    spec.test("a game's spec injects a failed write through the entry testing/ alone", function(expect)
        local world = testing.createMemoryWorld()
        local store = Kura.createStore({
            services = world.server("server-a"),
            storeName = "mygame",
        })
        local noCoins: Coins = { balance = 0 }
        local coins = store.slice({ key = "coins", default = noCoins })
        local loaded = store.loadAsync(1234567890)
        expect.truthy(loaded.ok, "loaded")
        coins.update(1234567890, function(data: Coins): Coins
            return { balance = data.balance + 5 }
        end)
        local key = store.nameOf(1234567890).key
        world.failNext("UpdateAsync", key, "after")
        expect.equal(store.saveAsync(1234567890), "Unknown", "the write landed, the call failed")
        expect.equal(store.saveAsync(1234567890), "Saved")
        world.failNext("UpdateAsync", key, "before")
        expect.equal(store.saveAsync(1234567890), "Unknown", "nothing was written, the call failed")
    end)
end
