-- Brings a run to rest, the same way for every scenario: the servers still running release what
-- they hold and stop, the frozen ones never come back, and a fresh server then loads every
-- record, sweeps the decision keys that are left, and releases. Loading is what resolves a
-- record that holds a pending transaction, and the sweep is what clears a decision key nobody
-- acknowledged, so the final state is what the keys hold once everybody has come back once and
-- the tool has run once. Returns whether nothing was left: no pending transaction, no decision
-- key, no transfer on its way, no record held. Before it stops, the last server is asked what
-- each trade ended as (`outcome` of the module).
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferFormat = require("../transfers/TransferFormat")
local readStored = require("../transfers/readStored")
local readTrades = require("./readTrades")

local function userOf(key: string): number?
    return tonumber(string.match(key, "^u(%d+)$"))
end

-- Whether the keys hold nothing left to do, and whether nobody holds them.
local function quiet(stage: TradeTypes.Stage): (boolean, boolean)
    local settled, free = true, true
    for _, one in readTrades(stage.world, {}) do
        settled = settled and one.zone.pending == nil
        free = free and one.record.meta.owner.sessionId == nil
    end
    for _, one in readStored(stage.world, {}) do
        settled = settled and next(one.outbox) == nil and next(one.inbox) == nil
    end
    settled = settled and #stage.world.backend.keys(TradeFormat.DECISION_STORE) == 0
    return settled, free
end

local function waitFor(stage: TradeTypes.Stage, seconds: number, done: () -> boolean): boolean
    local waited = 0
    while not done() and waited < seconds do
        stage.sleep(1)
        waited += 1
    end
    return done()
end

local function restTrades(stage: TradeTypes.Stage, late: { [string]: string }): boolean
    local world = stage.world
    -- By index: a clone of the list would lose the generic calls of the orders module (old solver).
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        if node.server.status() == "running" then
            for userId in table.clone(node.base.sessions) do
                stage.leave(node, userId)
            end
        end
    end
    stage.sleep(TradeFormat.RELEASE_SECONDS)
    -- By index: a clone of the list would lose the generic calls of the orders module (old solver).
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        node.server.crash()
    end

    for round = 1, TradeFormat.REST_ROUNDS do
        local rest = stage.node(`rest{round}`)
        local users: { number } = {}
        for _, key in world.backend.keys(TransferFormat.PLAYER_STORE) do
            local userId = userOf(key)
            if userId ~= nil then
                table.insert(users, userId)
                stage.join(rest, userId)
            end
        end
        waitFor(stage, TradeFormat.LOAD_SECONDS, function(): boolean
            for _, userId in users do
                if rest.base.sessions[userId] == nil then
                    return false
                end
            end
            return true
        end)
        stage.sleep(5)
        -- What the module answers about each trade, while the records are held.
        local asked = false
        local transactions = rest.transactions
        rest.server.spawn(function()
            if transactions ~= nil then
                for _, trade in stage.trades do
                    late[trade.id] = transactions.outcome(trade.pending.id, { trade.seller, trade.buyer }) or "none"
                end
            end
            asked = true
        end)
        waitFor(stage, TradeFormat.RELEASE_SECONDS, function(): boolean
            return asked
        end)
        for _, userId in users do
            stage.leave(rest, userId)
        end
        waitFor(stage, TradeFormat.RELEASE_SECONDS, function(): boolean
            local _, free = quiet(stage)
            return free
        end)
        -- The tool: every decision key still there is swept, through short sessions.
        local swept = false
        rest.server.spawn(function()
            rest.sweep(world.backend.keys(TradeFormat.DECISION_STORE))
            swept = true
        end)
        waitFor(stage, TradeFormat.SETTLE_SECONDS, function(): boolean
            return swept
        end)
        stage.sleep(2)
        rest.server.crash()
        local settled, free = quiet(stage)
        if settled and free then
            return true
        end
    end
    return false
end

return restTrades
