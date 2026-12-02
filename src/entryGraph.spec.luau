-- The graph a game loads (requirement A8): every file the main entry `init.luau` requires,
-- directly or not, read from the sources. The memory world and the rest of `testing/` stay out of
-- it; they are the entry `testing/init.luau` of their own, for the game's specs.
local PlayerData = require("../src")
local SpecTypes = require("../bench/spec/SpecTypes")
local findGlobalReads = require("../bench/libraries/findGlobalReads")
local fs = require("@lune/fs")
local listSources = require("../bench/libraries/listSources")
local requireGraph = require("../bench/libraries/requireGraph")
local testing = require("./testing")

-- The Roblox globals only `findRobloxEngine` may name (design 3.1).
local ROBLOX_GLOBALS = { "game", "Instance", "Enum", "workspace", "script" }
local ENGINE_FILE = "src/core/services/findRobloxEngine.luau"

local MODULES =
    { "audit", "codecs", "drops", "gamePasses", "inbox", "playerText", "receipts", "switches", "transactions" }

local function graphOf(entry: string): { [string]: boolean }
    return requireGraph({ entry }).files
end

type Coins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("only findRobloxEngine names a Roblox global", function(expect)
        local named = findGlobalReads(fs.readFile(ENGINE_FILE), ROBLOX_GLOBALS)
        expect.truthy(#named > 0, "the scan finds the globals of findRobloxEngine")
        for _, file in listSources("src") do
            if file ~= ENGINE_FILE then
                for _, read in findGlobalReads(fs.readFile(file), ROBLOX_GLOBALS) do
                    expect.truthy(false, `{file}:{read.line} names the Roblox global {read.name}`)
                end
            end
        end
    end)

    spec.test("the main entry loads the core and none of testing/", function(expect)
        local graph = graphOf("src/init.luau")
        expect.truthy(graph["src/core/store/createPlayerData.luau"], "the core is read")
        for file in graph do
            expect.equal(string.find(file, "^src/testing/"), nil, `{file} is in a game's graph`)
        end
    end)

    spec.test("the main entry gives the core and every module a game creates", function(expect)
        local given: { [string]: unknown } = {
            createPlayerData = PlayerData.createPlayerData,
            createRobloxServices = PlayerData.createRobloxServices,
            bindPlayers = PlayerData.bindPlayers,
            perItem = PlayerData.perItem,
            exhaustiveMatch = PlayerData.exhaustiveMatch,
            createReceipts = PlayerData.createReceipts,
            createInbox = PlayerData.createInbox,
            createTransactions = PlayerData.createTransactions,
            createSwitches = PlayerData.createSwitches,
            createDrops = PlayerData.createDrops,
            createPlayerText = PlayerData.createPlayerText,
            createRobloxTextFilter = PlayerData.createRobloxTextFilter,
            createAudit = PlayerData.createAudit,
            createAnalyticsSink = PlayerData.createAnalyticsSink,
            mapEconomyEvents = PlayerData.mapEconomyEvents,
            createGamePasses = PlayerData.createGamePasses,
            sweepOutbox = PlayerData.sweepOutbox,
            sweepTransactions = PlayerData.sweepTransactions,
            erasurePatterns = PlayerData.erasurePatterns,
            readPages = PlayerData.readPages,
        }
        for name, value in given do
            expect.equal(type(value), "function", name)
        end
        expect.equal(type(PlayerData.codecs.record), "function", "the codecs")
        local graph = graphOf("src/init.luau")
        -- One way to load a module: the main entry, which holds them all.
        for _, module in MODULES do
            local found = false
            for file in graph do
                found = found or string.find(file, `^src/modules/{module}/`) ~= nil
            end
            expect.truthy(found, `the module {module} is in the graph of the entry`)
        end
    end)

    spec.test("the entry testing/ gives the memory world and checkDeclarations", function(expect)
        expect.truthy(graphOf("src/testing/init.luau")["src/testing/createMemoryWorld.luau"], "its memory world")
        expect.equal(type(testing.checkDeclarations), "function")
        expect.equal(type(testing.createMemoryWorld), "function")
        local world = testing.createMemoryWorld()
        local playerData =
            PlayerData.createPlayerData({ services = world.server("server-a"), game = "spec", dataVersion = 1 })
        local notes = playerData.slice({ key = "notes", default = { text = "" } })
        expect.truthy(playerData.loadAsync(1234567890).ok, "a game's spec loads a record in the memory world")
        expect.equal(playerData.read(1234567890, notes), { text = "" })
    end)

    spec.test("a game writes its own stores with the port types of the main entry alone", function(expect)
        local world = testing.createMemoryWorld()
        local services: PlayerData.Services = world.server("server-a")
        local inner: PlayerData.DataStores = services.dataStores
        local writes = 0
        -- A store that counts the writes of the records, typed by the entry, never by core/.
        local function counted(store: PlayerData.DataStore): PlayerData.DataStore
            return {
                UpdateAsync = function(_: PlayerData.DataStore, key: string, transform: PlayerData.Transform)
                    writes += 1
                    return store:UpdateAsync(key, function(value: unknown, info: PlayerData.KeyInfo?)
                        return transform(value, info)
                    end)
                end,
                SetAsync = function(_: PlayerData.DataStore, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
                RemoveAsync = store.RemoveAsync,
            }
        end
        local stores: PlayerData.DataStores = {
            get = function(name: string): PlayerData.DataStore
                return counted(inner.get(name))
            end,
            getFresh = inner.getFresh,
        }
        services.dataStores = stores
        local playerData = PlayerData.createPlayerData({ services = services, game = "spec", dataVersion = 1 })
        playerData.slice({ key = "notes", default = { text = "" } })
        expect.truthy(playerData.loadAsync(1234567890).ok, "loaded through the game's stores")
        expect.equal(playerData.saveAsync(1234567890), "Saved")
        expect.truthy(writes >= 2, "the acquisition and the save went through the game's store")
    end)

    spec.test("a game's spec injects a failed write through the entry testing/ alone", function(expect)
        local world = testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({
            services = world.server("server-a"),
            game = "mygame",
            dataVersion = 1,
            environment = "test",
        })
        local noCoins: Coins = { balance = 0 }
        local coins = playerData.slice({ key = "coins", default = noCoins })
        local loaded = playerData.loadAsync(1234567890)
        expect.truthy(loaded.ok, "loaded")
        coins.update(1234567890, function(data: Coins): Coins
            return { balance = data.balance + 5 }
        end)
        local key = playerData.nameOf(1234567890).key
        world.failNext("UpdateAsync", key, "after")
        expect.equal(playerData.saveAsync(1234567890), "Unknown", "the write landed, the call failed")
        expect.equal(playerData.saveAsync(1234567890), "Saved")
        world.failNext("UpdateAsync", key, "before")
        expect.equal(playerData.saveAsync(1234567890), "Unknown", "nothing was written, the call failed")
    end)
end
