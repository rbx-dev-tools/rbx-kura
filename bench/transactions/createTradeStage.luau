-- What a transaction scenario works with: servers, players joining and leaving, and the actions
-- of the test game. The actions are the synchronous calls a game makes, made from the director
-- thread on behalf of a server; whatever yields (a load, a release) runs on a thread of that
-- server, so a crash stops it where it stands.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local TradeTypes = require("./TradeTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTradeNode = require("./createTradeNode")

local function createTradeStage(world: WorldTypes.World, library: TradeTypes.Library): TradeTypes.Stage
    local nodes: { TradeTypes.Node } = {}
    local trades: { TradeTypes.Trade } = {}
    local violations: { TradeTypes.Violation } = {}

    local function running(node: TradeTypes.Node): boolean
        return node.server.status() == "running"
    end

    return {
        world = world,
        random = world.scenarioRandom,
        library = library,
        nodes = nodes,
        trades = trades,
        violations = violations,
        node = function(name: string, options: TradeTypes.NodeOptions?): TradeTypes.Node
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
            if not running(node) then
                return nil
            end
            local id = world.nextId("trade")
            local pending = node.transact({
                { kind = "operation", id = seller, operation = "Bag.give", args = { id = item } },
                { kind = "operation", id = buyer, operation = "Bag.receive", args = { id = item } },
                { kind = "operation", id = buyer, operation = "Coins.giveGift", args = { id = id, amount = price } },
                {
                    kind = "operation",
                    id = seller,
                    operation = "Coins.receiveGift",
                    args = { id = id, amount = price },
                },
            })
            local trade: TradeTypes.Trade = {
                id = id,
                seller = seller,
                buyer = buyer,
                item = item,
                price = price,
                pending = pending,
            }
            table.insert(trades, trade)
            return trade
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
end

return createTradeStage
