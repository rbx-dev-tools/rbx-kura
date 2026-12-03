-- What the modules do between a player of one instance and a world of another on the same server
-- (`docs/transactions.md`, "Players and worlds"): a transaction applies across the instances of
-- one group (design 36) and refuses a world held by an instance outside it, and a transfer of the
-- inbox reaches the world when both instances share the store name. Each test is a scenario of one
-- seed, checked as every scenario is, with what it saw itself.
local SpecTypes = require("../spec/SpecTypes")
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local checkTrades = require("./checkTrades")
local createCore = require("../transfers/createCore")
local runTradeScenario = require("./runTradeScenario")
local shaped = require("../transfers/shaped")

local WORLD = "w9"
local USER = 1234567890
local BAG: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function violationsOf(run: (stage: TradeTypes.Stage) -> ()): { string }
    local scenario: TradeTypes.Scenario = { name = "spec", summary = "", proves = {}, patterns = {}, run = run }
    local found: { string } = {}
    for _, violation in checkTrades(runTradeScenario(scenario, "ours", 1)).violations do
        table.insert(found, `{violation.id}: {violation.rule}; {violation.detail}`)
    end
    return found
end

-- A server with two instances, a player on one and a world on the other, the player with an item.
local function open(stage: TradeTypes.Stage, options: TradeTypes.NodeOptions): (TradeTypes.Node, string?)
    local node = stage.node("A", options)
    stage.hold(node, WORLD)
    stage.join(node, USER)
    stage.held(node, WORLD, 30)
    stage.joined(node, USER, 30)
    stage.mint(node, USER, 50)
    local item = stage.mintItem(node, USER)
    stage.sleep(13)
    return node, item
end

-- Whether the world instance of the node holds the item.
local function worldHolds(node: TradeTypes.Node, item: string?): boolean
    local split = node.split
    local data = if split ~= nil then split.core.read(WORLD, "bag") else nil
    return data ~= nil and item ~= nil and shaped(BAG, data).items[item] == "held"
end

return function(spec: SpecTypes.Spec)
    spec.test("a transaction between a player and a world of another instance of the group applies", function(expect)
        local ok = false
        local credited = false
        local found = violationsOf(function(stage)
            local node, item = open(stage, { split = true })
            local trade = stage.move(node, USER, WORLD, item, 5)
            stage.sleep(5)
            local result = if trade ~= nil then trade.pending.result() else nil
            ok = result ~= nil and result.ok
            credited = worldHolds(node, item)
        end)
        expect.truthy(ok, "one transaction across the two instances")
        expect.truthy(credited, "the world holds the item")
        expect.equal(found, {}, "no copy and no loss")
    end)

    spec.test("the instances of a server with a request budget share its one write window", function(expect)
        local ok = false
        local credited = false
        local shared = true
        local found = violationsOf(function(stage)
            local node, item = open(stage, { span = true, budget = true })
            -- The window the budget gives this server: any instance made with it later gets it too.
            local later = createCore(node.server, stage.world, "benchspec", nil, true)
            local window = later.services.writes
            shared = window ~= nil and node.base.core.services.writes == window
            for _, instance in { node.split, node.extras.box, node.extras.loot } do
                shared = shared and instance ~= nil and instance.core.services.writes == window
            end
            local trade = stage.move(node, USER, WORLD, item, 5)
            stage.sleep(5)
            local result = if trade ~= nil then trade.pending.result() else nil
            ok = result ~= nil and result.ok
            credited = worldHolds(node, item)
        end)
        expect.truthy(shared, "one window, the budget's, on the four instances")
        expect.truthy(ok, "one transaction across the instances")
        expect.truthy(credited, "the world holds the item")
        expect.equal(found, {}, "no copy and no loss")
    end)

    spec.test("a transaction with a world held by an instance outside the group is refused", function(expect)
        local reason: string? = nil
        local found = violationsOf(function(stage)
            local node, item = open(stage, { shareName = true })
            local trade = stage.move(node, USER, WORLD, item, 5)
            stage.sleep(5)
            local result = if trade ~= nil then trade.pending.result() else nil
            reason = if result ~= nil and not result.ok then result.reason else nil
        end)
        expect.equal(reason, "NotLoaded", "the world is held by an instance the module does not know")
        expect.equal(found, {}, "nothing moved")
    end)

    spec.test(
        "a transfer of the inbox reaches a world held by another instance of the same store name",
        function(expect)
            local credited = false
            local found = violationsOf(function(stage)
                local node, item = open(stage, { shareName = true })
                expect.truthy(stage.send(node, USER, WORLD, item, 5), "sent")
                stage.sleep(30)
                credited = worldHolds(node, item)
            end)
            expect.truthy(credited, "the world holds the item")
            expect.equal(found, {}, "no copy and no loss")
        end
    )
end
