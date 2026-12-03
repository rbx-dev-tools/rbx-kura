-- What a transaction scenario works with: servers, players joining and leaving, worlds held by a
-- server with no player, and the actions of the test game. The actions are the synchronous calls
-- a game makes, made from the director thread on behalf of a server; whatever yields (a load, a
-- release) runs on a thread of that server, so a crash stops it where it stands.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local KuraTypes = require("../../src/KuraTypes")
local ShopTypes = require("./ShopTypes")
local SimFormat = require("../sim/SimFormat")
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTradeNode = require("./createTradeNode")
local createWorldFor = require("./createWorldFor")
local holdWorld = require("./holdWorld")
local resumeWorlds = require("./resumeWorlds")
local sendBetween = require("./sendBetween")
local shaped = require("../transfers/shaped")
local worldSide = require("./worldSide")

local REALM: TransferGameTypes.Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }

local function createTradeStage(world: WorldTypes.World, library: TradeTypes.Library): TradeTypes.Stage
    local nodes: { TradeTypes.Node } = {}
    local trades: { TradeTypes.Trade } = {}
    local creations: { TradeTypes.Creation } = {}
    local violations: { TradeTypes.Violation } = {}
    local shop: ShopTypes.Shop = { purchases = {}, redemptions = {} }

    local function running(node: TradeTypes.Node): boolean
        return node.server.status() == "running"
    end

    -- Starts a transaction where each leg moves its item from its giver to its receiver and `payer`
    -- gives `price` coins to `payee`, and keeps it for the checks. `item` and `seller`, `buyer` name
    -- the one item of a trade or a move, nil for a bundle of several.
    local function record(
        node: TradeTypes.Node,
        legs: { TradeTypes.ItemLeg },
        item: string?,
        price: number,
        payer: KuraTypes.Id,
        payee: KuraTypes.Id
    ): TradeTypes.Trade?
        if not running(node) then
            return nil
        end
        local id = world.nextId("trade")
        local steps: { KuraTypes.OperationStep } = {}
        local function step(stepId: KuraTypes.Id, operation: string, args: unknown)
            local one: KuraTypes.OperationStep = { kind = "operation", id = stepId, operation = operation, args = args }
            table.insert(steps, one)
        end
        for _, leg in legs do
            step(leg.from, "Bag.give", { id = leg.item })
            step(leg.to, "Bag.receive", { id = leg.item })
        end
        local coins = { id = id, amount = price }
        step(payer, "Coins.giveGift", coins)
        step(payee, "Coins.receiveGift", coins)
        local trade: TradeTypes.Trade = {
            id = id,
            seller = if item ~= nil then legs[1].from else payer,
            buyer = if item ~= nil then legs[1].to else payee,
            item = item,
            price = price,
            payer = payer,
            payee = payee,
            pending = node.transact(steps),
        }
        table.insert(trades, trade)
        return trade
    end

    local layout: TradeTypes.NodeOptions = {}
    local stage: TradeTypes.Stage = {
        world = world,
        random = world.scenarioRandom,
        library = library,
        nodes = nodes,
        trades = trades,
        creations = creations,
        shop = shop,
        violations = violations,
        layout = layout,
        node = function(name: string, options: TradeTypes.NodeOptions?): TradeTypes.Node
            if #nodes == 0 and options ~= nil then
                -- The layout of the stage is the first server's, its instances only.
                layout.split, layout.span, layout.shareName = options.split, options.span, options.shareName
                layout.shop = options.shop
            end
            local node = createTradeNode(world, name, library, options)
            table.insert(nodes, node)
            return node
        end,
        sleep = world.sleep,
        join = function(node: TradeTypes.Node, userId: number)
            node.server.spawn(function()
                local session = node.base.core.load(userId)
                if session ~= nil then
                    node.base.sessions[userId] = session
                end
            end)
        end,
        joined = function(node: TradeTypes.Node, userId: number, timeout: number): boolean
            local waited = 0
            while node.base.sessions[userId] == nil and waited < timeout and running(node) do
                world.sleep(0.25)
                waited += 0.25
            end
            return node.base.sessions[userId] ~= nil
        end,
        leave = function(node: TradeTypes.Node, userId: number)
            local session = node.base.sessions[userId]
            node.base.sessions[userId] = nil
            if session ~= nil then
                node.server.spawn(function()
                    node.base.core.release(session)
                end)
            end
        end,
        mint = function(node: TradeTypes.Node, userId: number, amount: number): boolean
            return running(node) and node.base.core.apply(userId, "Coins.mint", amount).ok
        end,
        mintItem = function(node: TradeTypes.Node, userId: number): string?
            local id = world.nextId("item")
            if running(node) and node.base.core.apply(userId, "Bag.mint", { id = id }).ok then
                return id
            end
            return nil
        end,
        gift = function(node: TradeTypes.Node, from: number, to: number, amount: number): boolean
            if not running(node) then
                return false
            end
            local args = { id = world.nextId("gift"), amount = amount }
            return node.base.inbox.send(from, to, node.base.gift, args).status() ~= "failed"
        end,
        trade = function(
            node: TradeTypes.Node,
            seller: number,
            buyer: number,
            item: string,
            price: number
        ): TradeTypes.Trade?
            return record(node, { { from = seller, to = buyer, item = item } }, item, price, buyer, seller)
        end,
        hold = function(node: TradeTypes.Node, worldId: string)
            node.server.spawn(function()
                holdWorld(node, worldId)
            end)
        end,
        held = function(node: TradeTypes.Node, worldId: string, timeout: number): boolean
            local _, worlds = worldSide(node, worldId)
            local waited = 0
            while worlds[worldId] == nil and waited < timeout and running(node) do
                world.sleep(0.25)
                waited += 0.25
            end
            return worlds[worldId] ~= nil
        end,
        free = function(node: TradeTypes.Node, worldId: string)
            local core, worlds = worldSide(node, worldId)
            local session = worlds[worldId]
            worlds[worldId] = nil
            if session ~= nil then
                node.server.spawn(function()
                    core.release(session)
                end)
            end
        end,
        move = function(
            node: TradeTypes.Node,
            from: KuraTypes.Id,
            to: KuraTypes.Id,
            item: string?,
            amount: number
        ): TradeTypes.Trade?
            local legs: { TradeTypes.ItemLeg } = if item ~= nil then { { from = from, to = to, item = item } } else {}
            return record(node, legs, item, amount, from, to)
        end,
        bundle = function(
            node: TradeTypes.Node,
            legs: { TradeTypes.ItemLeg },
            payer: KuraTypes.Id,
            payee: KuraTypes.Id,
            amount: number
        ): TradeTypes.Trade?
            return record(node, legs, nil, amount, payer, payee)
        end,
        despawn = function(node: TradeTypes.Node, worldId: string, item: string): boolean
            local core = worldSide(node, worldId)
            return running(node) and core.apply(worldId, "Bag.despawn", { id = item }).ok
        end,
        send = function(
            node: TradeTypes.Node,
            from: KuraTypes.Id,
            to: KuraTypes.Id,
            item: string?,
            amount: number
        ): boolean
            return running(node) and sendBetween(world, node, from, to, item, amount)
        end,
        create = function(node: TradeTypes.Node, userId: number): string?
            local data = if running(node) then node.base.core.read(userId, "realm") else nil
            if data == nil then
                return nil
            end
            -- The idempotence key: the player's next number, read from the record.
            local worldId = `w{string.format("%d", userId)}-{shaped(REALM, data).next + 1}`
            local creation: TradeTypes.Creation = { world = worldId, owner = userId, pending = nil }
            table.insert(creations, creation)
            node.server.spawn(function()
                createWorldFor(node, userId, worldId, creation)
            end)
            return worldId
        end,
        resume = function(node: TradeTypes.Node, userId: number): () -> boolean
            local done = false
            node.server.spawn(function()
                resumeWorlds(node, userId)
                done = true
            end)
            return function(): boolean
                return done or not running(node)
            end
        end,
        shutdown = function(node: TradeTypes.Node)
            if running(node) then
                world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                    node.server.shutdown()
                end)
            end
        end,
        watchWrites = function(server: string, observer: (count: number, store: string, key: string) -> ()): () -> ()
            local count = 0
            return world.watchCommits(function(commit: DataStoreTypes.Commit)
                if commit.writer == server then
                    count += 1
                    observer(count, commit.store, commit.key)
                end
            end)
        end,
        expect = function(holds: boolean, id: string, rule: string, detail: string)
            if not holds then
                table.insert(violations, { id = id, rule = rule, detail = detail })
            end
        end,
    }
    return stage
end

return createTradeStage
