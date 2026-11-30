-- What a transfer scenario works with: servers, players joining and leaving, and the actions of
-- the test game. The actions are the synchronous calls a game makes (`send`, `drop`, `pickUp`),
-- made from the director thread on behalf of a server; whatever yields (a load, a release) runs
-- on a thread of that server, so a crash stops it where it stands.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createNode = require("./createNode")

local function createTransferStage(world: WorldTypes.World, limits: InboxTypes.Config?): TransferTypes.Stage
    local started: { TransferTypes.Pending } = {}
    local nodes: { TransferTypes.Node } = {}
    -- Per pair, the number of the last letter written: it rises for the whole run.
    local letters: { [string]: number } = {}

    local function running(node: TransferTypes.Node): boolean
        return node.server.status() == "running"
    end

    local function keep(pending: TransferTypes.Pending): TransferTypes.Pending
        table.insert(started, pending)
        return pending
    end

    local function gift(
        node: TransferTypes.Node,
        from: number,
        to: number,
        amount: number,
        bonus: boolean
    ): TransferTypes.Pending?
        if not running(node) then
            return nil
        end
        local transfer = if bonus then node.bonus else node.gift
        return keep(node.inbox.send(from, to, transfer, { id = world.nextId("gift"), amount = amount }))
    end

    return {
        world = world,
        random = world.scenarioRandom,
        nodes = nodes,
        started = started,
        node = function(name: string, options: TransferTypes.NodeOptions?): TransferTypes.Node
            local made: TransferTypes.NodeOptions = options or {}
            if made.limits == nil then
                made.limits = limits
            end
            local node = createNode(world, name, made)
            table.insert(nodes, node)
            return node
        end,
        sleep = world.sleep,
        join = function(node: TransferTypes.Node, userId: number)
            node.server.spawn(function()
                local session = node.standin.load(userId)
                if session ~= nil then
                    node.sessions[userId] = session
                end
            end)
        end,
        joined = function(node: TransferTypes.Node, userId: number, timeout: number): boolean
            local waited = 0
            while node.sessions[userId] == nil and waited < timeout and running(node) do
                world.sleep(0.25)
                waited += 0.25
            end
            return node.sessions[userId] ~= nil
        end,
        leave = function(node: TransferTypes.Node, userId: number)
            local session = node.sessions[userId]
            node.sessions[userId] = nil
            if session ~= nil then
                node.server.spawn(function()
                    node.standin.release(session)
                end)
            end
        end,
        mint = function(node: TransferTypes.Node, userId: number, amount: number): boolean
            return running(node) and node.standin.apply(userId, "Coins.mint", amount).ok
        end,
        gift = function(node: TransferTypes.Node, from: number, to: number, amount: number): TransferTypes.Pending?
            return gift(node, from, to, amount, false)
        end,
        bonus = function(node: TransferTypes.Node, from: number, to: number, amount: number): TransferTypes.Pending?
            return gift(node, from, to, amount, true)
        end,
        letter = function(node: TransferTypes.Node, from: number, to: number): TransferTypes.Pending?
            if not running(node) then
                return nil
            end
            local host = node.standin.host
            local source, target = host.recordOf(from), host.recordOf(to)
            local pair = `{source}>{target}`
            local n = (letters[pair] or 0) + 1
            letters[pair] = n
            return keep(node.inbox.send(from, to, node.letter, { from = source, to = target, n = n }))
        end,
        mintItem = function(node: TransferTypes.Node, userId: number): string?
            local id = world.nextId("item")
            if running(node) and node.standin.apply(userId, "Bag.mint", { id = id }).ok then
                return id
            end
            return nil
        end,
        hand = function(node: TransferTypes.Node, from: number, to: number, item: string): TransferTypes.Pending?
            if not running(node) then
                return nil
            end
            return keep(node.inbox.send(from, to, node.hand, { id = item }))
        end,
        drop = function(node: TransferTypes.Node, userId: number, item: string): boolean
            return running(node) and node.drops.drop(userId, node.items, item, { id = item }).ok
        end,
        pickUp = function(node: TransferTypes.Node, userId: number, item: string): TransferTypes.Pending?
            if not running(node) then
                return nil
            end
            return keep(node.drops.pickUp(userId, item))
        end,
    }
end

return createTransferStage
