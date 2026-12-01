-- The graph a game loads (requirement A8): every file the main entry `init.luau` requires,
-- directly or not, read from the sources. The memory world and the rest of `testing/` stay out of
-- it; they are the entry `testing/init.luau` of their own, for the game's specs.
local PlayerData = require("../src")
local SpecTypes = require("../bench/spec/SpecTypes")
local requireGraph = require("../bench/libraries/requireGraph")
local testing = require("./testing")

local function graphOf(entry: string): { [string]: boolean }
    return requireGraph({ entry }).files
end

return function(spec: SpecTypes.Spec)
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
        }
        for name, value in given do
            expect.equal(type(value), "function", name)
        end
        expect.equal(type(PlayerData.codecs.record), "function", "the codecs")
        local graph = graphOf("src/init.luau")
        for _, module in { "receipts", "inbox", "transactions", "switches", "drops", "playerText", "audit", "codecs" } do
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
        local playerData = PlayerData.createPlayerData(world.server("server-a"), { game = "spec", dataVersion = 1 })
        local notes = playerData.slice({ key = "notes", default = { text = "" } })
        expect.truthy(playerData.loadAsync(1234567890).ok, "a game's spec loads a record in the memory world")
        expect.equal(playerData.read(1234567890, notes), { text = "" })
    end)
end
