-- The graphs a game loads (requirement A8): every file an entry requires, directly or not, read
-- from the sources. The main entry `init.luau` loads the core and no module: each module is an
-- entry of its own (`modules/<name>/init.luau`), which a game requires only when it turns the
-- module on. The memory world and the rest of `testing/` stay out of every one of them; they are
-- the entry `testing/init.luau` of their own, for the game's specs.
local PlayerData = require("../src")
local SpecTypes = require("../bench/spec/SpecTypes")
local requireGraph = require("../bench/libraries/requireGraph")
local testing = require("./testing")

local MODULES =
    { "audit", "codecs", "drops", "gamePasses", "inbox", "playerText", "receipts", "switches", "transactions" }

local function graphOf(entry: string): { [string]: boolean }
    return requireGraph({ entry }).files
end

type Coins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("the main entry loads the core, no module and none of testing/", function(expect)
        local graph = graphOf("src/init.luau")
        expect.truthy(graph["src/core/store/createPlayerData.luau"], "the core is read")
        for file in graph do
            expect.equal(string.find(file, "^src/testing/"), nil, `{file} is in a game's graph`)
            local module = string.match(file, "^src/modules/([^/]+)/")
            expect.equal(module, nil, `{file} is loaded by a game that turns no module on`)
        end
    end)

    spec.test("each module is an entry of its own that loads no other module and none of testing/", function(expect)
        for _, name in MODULES do
            local graph = graphOf(`src/modules/{name}/init.luau`)
            expect.truthy(graph[`src/modules/{name}/init.luau`], `the entry of {name}`)
            for file in graph do
                expect.equal(string.find(file, "^src/testing/"), nil, `{file} is in the graph of {name}`)
                local other = string.match(file, "^src/modules/([^/]+)/")
                -- A module may read the formats and types of another, never its code.
                if other ~= nil and other ~= name then
                    local leaf = string.match(file, "([^/]+)%.luau$") or ""
                    expect.truthy(
                        string.find(leaf, "Format$") ~= nil or string.find(leaf, "Types$") ~= nil,
                        `{name} loads {file}`
                    )
                end
            end
        end
    end)

    spec.test("each module entry gives its builders", function(expect)
        local Receipts = require("./modules/receipts")
        local Audit = require("./modules/audit")
        local Codecs = require("./modules/codecs")
        local Drops = require("./modules/drops")
        local GamePasses = require("./modules/gamePasses")
        local Inbox = require("./modules/inbox")
        local PlayerText = require("./modules/playerText")
        local Switches = require("./modules/switches")
        local Transactions = require("./modules/transactions")
        expect.equal(type(Receipts.createReceipts), "function")
        expect.equal(type(Audit.createAudit), "function")
        expect.equal(type(Audit.createAnalyticsSink), "function")
        expect.equal(type(Codecs.record), "function")
        expect.equal(type(Drops.createDrops), "function")
        expect.equal(type(GamePasses.createGamePasses), "function")
        expect.equal(type(Inbox.createInbox), "function")
        expect.equal(type(PlayerText.createPlayerText), "function")
        expect.equal(type(Switches.createSwitches), "function")
        expect.equal(type(Transactions.createTransactions), "function")
    end)

    spec.test("the entry testing/ gives checkDeclarations and the memory world", function(expect)
        expect.truthy(graphOf("src/testing/init.luau")["src/testing/createMemoryWorld.luau"], "its memory world")
        expect.equal(type(testing.checkDeclarations), "function")
        expect.equal(type(testing.createMemoryWorld), "function")
    end)

    spec.test("a game's spec injects a failed write through the entry testing/ alone", function(expect)
        local world = testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData(world.server("server-a"), {
            game = "mygame",
            dataVersion = 1,
            environment = "test",
        })
        local noCoins: Coins = { balance = 0 }
        local coins = playerData.slice({ key = "coins", default = noCoins })
        local loaded = playerData.loadAsync(1234567890)
        expect.truthy(loaded.ok, "loaded")
        playerData.update(1234567890, coins, function(data: Coins): Coins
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
