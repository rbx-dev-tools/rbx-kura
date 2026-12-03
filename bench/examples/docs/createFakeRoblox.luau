-- One server of the memory world seen as a Roblox server, for the specs of the getting started
-- page: the few Roblox globals its scripts touch (Players, leaderstats, a ProximityPrompt, two
-- RemoteEvents, MarketplaceService, `task.wait`), faked over the services of the memory world.
-- The library the script receives is the real one, except where it would find the Roblox engine:
-- `createRobloxServices` answers the memory world's services, and `createStore` with no
-- `services` runs on them, so a script calls the library exactly as the page shows it.
--
-- The fake engine is `any` on purpose, as the real engine is for this repository: the standard
-- platform the analysis runs on knows no Roblox type.
local Kura = require("../../../src")
local Receipts = require("../../../modules/receipts")
local ServiceTypes = require("../../../src/core/services/ServiceTypes")
local TestingTypes = require("../../../src/testing/TestingTypes")
local TutorialTypes = require("./tutorial/TutorialTypes")

type Listener = (...any) -> ()

local function createFakeRoblox(world: TestingTypes.MemoryWorld, jobId: string): TutorialTypes.FakeServer
    local services = world.server(jobId)
    local stage = world.players(jobId)
    local instances: { any } = {}
    local players: { any } = {}
    local told: { [number]: { string } } = {}
    local script: thread? = nil

    local function event(): any
        local listeners: { Listener } = {}
        return {
            Connect = function(_: any, listener: Listener)
                table.insert(listeners, listener)
            end,
            fire = function(...: any)
                for _, listener in table.clone(listeners) do
                    listener(...)
                end
            end,
        }
    end

    local function newInstance(className: string): any
        local instance: any = { ClassName = className, Name = className }
        instance.FindFirstChild = function(self: any, name: string): any
            for _, other in instances do
                if other.Parent == self and other.Name == name then
                    return other
                end
            end
            return nil
        end
        -- Destroys the instance and everything under it.
        instance.Destroy = function(self: any)
            for _, other in table.clone(instances) do
                if other.Parent == self then
                    other:Destroy()
                end
            end
            local index = table.find(instances, self)
            if index ~= nil then
                table.remove(instances, index)
            end
            self.Parent = nil
        end
        table.insert(instances, instance)
        return instance
    end

    local function playerOf(userId: number): any
        for _, player in players do
            if player.UserId == userId then
                return player
            end
        end
        return nil
    end

    local Players = {
        PlayerAdded = event(),
        PlayerRemoving = event(),
        GetPlayerByUserId = function(_: any, userId: number): any
            return playerOf(userId)
        end,
        -- Every id from 1 to 2^32 is an account; another one raises, as for no account.
        GetNameFromUserIdAsync = function(_: any, userId: number): string
            assert(userId >= 1 and userId < 2 ^ 32, "HTTP 400 (Bad Request)")
            return `Player{userId}`
        end,
        GetPlayers = function(_: any): { any }
            return table.clone(players)
        end,
    }
    local shopMessage = {
        FireClient = function(_: any, player: any, text: string)
            told[player.UserId] = told[player.UserId] or {}
            table.insert(told[player.UserId], text)
        end,
    }
    local remotes: { [string]: any } = {
        GiftCoins = { OnServerEvent = event() },
        ToggleMusic = { OnServerEvent = event() },
        ShopMessage = shopMessage,
        GetSettings = {},
    }
    local MarketplaceService: any = {}
    local roots: { [string]: any } = {
        Players = Players,
        ServerStorage = {},
        ReplicatedStorage = remotes,
        MarketplaceService = MarketplaceService,
    }
    local game = {
        GetService = function(_: any, name: string): any
            return assert(roots[name], `the fake has no service {name}`)
        end,
    }
    local prompt = { Triggered = event() }
    local workspace = { Shop = { ProximityPrompt = prompt } }
    local task = {
        wait = function(seconds: number): number
            assert(coroutine.running() == script, "only the script waits")
            coroutine.yield()
            return seconds
        end,
    }
    local Instance = { new = newInstance }
    -- `any`: a plain table stands for the enums, whose types only the engine can make.
    local Enum: any = {
        ProductPurchaseDecision = { PurchaseGranted = "PurchaseGranted", NotProcessedYet = "NotProcessedYet" },
    }
    local function warn(message: string)
        table.insert(world.warnings, message)
    end

    -- Where the real library finds the engine of the script (`findRobloxEngine`), this one finds
    -- the memory world: the services of the engine are the world's, and an instance made with no
    -- `services` runs on them, as one made on Roblox runs on the engine's.
    local library = table.clone(Kura)
    library.createRobloxServices = function(options: ServiceTypes.RobloxOptions?): ServiceTypes.Services
        assert(options == nil, "the scripts of the pages hand the library nothing")
        return services
    end
    library.createStore = function(config: Kura.Config): Kura.Store
        assert(config.services == nil, "the scripts of the pages let the library find the engine")
        local given = table.clone(config)
        given.services = library.createRobloxServices()
        return Kura.createStore(given)
    end

    local function resume()
        local running = assert(script, "no script runs")
        local ok, problem = coroutine.resume(running)
        if not ok then
            error(debug.traceback(running, tostring(problem)), 0)
        end
    end

    return {
        run = function(step: TutorialTypes.Script)
            script = coroutine.create(function()
                step(game, task, Instance, Enum, warn, workspace, library)
            end)
            resume()
        end,
        minute = function()
            world.advance(60)
            resume()
        end,
        join = function(userId: number)
            local player = newInstance("Player")
            player.Name = `Player{userId}`
            player.UserId = userId
            table.insert(players, player)
            Players.PlayerAdded.fire(player)
            stage.join(userId)
        end,
        leave = function(userId: number)
            local player = playerOf(userId)
            Players.PlayerRemoving.fire(player)
            stage.leave(userId)
            table.remove(players, table.find(players, player))
        end,
        stat = function(userId: number, name: string): number?
            local player = playerOf(userId)
            local leaderstats = player and player:FindFirstChild("leaderstats")
            local value = leaderstats and leaderstats:FindFirstChild(name)
            return value and value.Value
        end,
        leaderstatsOf = function(userId: number): number
            local count = 0
            for _, instance in instances do
                local parent = instance.Parent
                if instance.Name == "leaderstats" and parent ~= nil and parent.UserId == userId then
                    count += 1
                end
            end
            return count
        end,
        prompt = function(userId: number)
            prompt.Triggered.fire(playerOf(userId))
        end,
        fire = function(userId: number, name: string, ...: unknown)
            remotes[name].OnServerEvent.fire(playerOf(userId), ...)
        end,
        invoke = function(userId: number, name: string, ...: unknown): unknown
            return remotes[name].OnServerInvoke(playerOf(userId), ...)
        end,
        purchase = function(receipt: Receipts.ReceiptInfo): unknown
            return MarketplaceService.ProcessReceipt(receipt)
        end,
        told = function(userId: number): { string }
            return told[userId] or {}
        end,
    }
end

return createFakeRoblox
