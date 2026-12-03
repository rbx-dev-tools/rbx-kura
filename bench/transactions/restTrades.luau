-- Brings a run to rest, the same way for every scenario: the servers still running release what
-- they hold and stop, the frozen ones never come back, and a fresh server then loads every
-- record, players and worlds, finishes the worlds being created, sweeps the decision keys that
-- are left, and releases. Loading is what resolves a record that holds a pending transaction,
-- and the sweep is what clears a decision key nobody acknowledged, so the final state is what the
-- keys hold once everybody has come back once and the tool has run once. Returns whether nothing
-- was left: no pending transaction, no decision key, no transfer on its way, no record held.
-- Before it stops, the last server is asked what each trade ended as (`outcome` of the module).
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferFormat = require("../transfers/TransferFormat")
local heldWorldIds = require("./heldWorldIds")
local readStored = require("../transfers/readStored")
local readTrades = require("./readTrades")
local worldSide = require("./worldSide")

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
    -- The nodes as they are now: a node added on the way is not one of them. By index: the old
    -- solver drops the generic members of a node from a clone of the list.
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        if node.server.status() == "running" then
            for userId in table.clone(node.base.sessions) do
                stage.leave(node, userId)
            end
            for _, worldId in heldWorldIds(node) do
                stage.free(node, worldId)
            end
        end
    end
    stage.sleep(TradeFormat.RELEASE_SECONDS)
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        node.server.crash()
    end

    for round = 1, TradeFormat.REST_ROUNDS do
        local rest = stage.node(`rest{round}`, stage.layout)
        local worldRecords = 0
        for _, place in TransferFormat.RECORD_STORES do
            if place.store ~= TransferFormat.PLAYER_STORE then
                worldRecords += #world.backend.keys(place.store)
            end
        end
        if worldRecords > TradeFormat.REST_MANY_RECORDS then
            -- A story with hundreds of records: the budget of a server with no player could not
            -- load them all in a round, so the rest server counts as a full one. The others keep
            -- their timing.
            for index = 1, TradeFormat.REST_PLAYERS do
                rest.server.playerJoined(TradeFormat.REST_FIRST_USER + index)
            end
        end
        local users: { number } = {}
        for _, key in world.backend.keys(TransferFormat.PLAYER_STORE) do
            local userId = userOf(key)
            if userId ~= nil then
                table.insert(users, userId)
                stage.join(rest, userId)
            end
        end
        -- The worlds too, each by the instance that holds its store on a server of the stage's
        -- layout: loading a world is what resolves its pending transaction and credits its inbox.
        local worldIds: { string } = {}
        for _, place in TransferFormat.RECORD_STORES do
            if place.store ~= TransferFormat.PLAYER_STORE then
                for _, key in world.backend.keys(place.store) do
                    local worldId = string.sub(key, 2)
                    table.insert(worldIds, worldId)
                    stage.hold(rest, worldId)
                end
            end
        end
        waitFor(stage, TradeFormat.LOAD_SECONDS, function(): boolean
            for _, userId in users do
                if rest.base.sessions[userId] == nil then
                    return false
                end
            end
            for _, worldId in worldIds do
                local _, worlds = worldSide(rest, worldId)
                if worlds[worldId] == nil then
                    return false
                end
            end
            return true
        end)
        stage.sleep(5)
        -- What a game runs at each load: the worlds a player's index lists as being created. Only
        -- in a run that created worlds, so that the other runs keep their timing.
        local resuming: { number } = if #stage.creations > 0 then users else {}
        local resumed: { () -> boolean } = {}
        for _, userId in resuming do
            table.insert(resumed, stage.resume(rest, userId))
        end
        waitFor(stage, TradeFormat.SETTLE_SECONDS, function(): boolean
            for _, done in resumed do
                if not done() then
                    return false
                end
            end
            return true
        end)
        -- What the module answers about each trade, while the records are held.
        local asked = false
        local transactions = rest.transactions
        rest.server.spawn(function()
            if transactions ~= nil then
                for _, trade in stage.trades do
                    late[trade.id] = transactions.outcomeAsync(trade.pending.id, { trade.payer, trade.payee }) or "none"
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
        for _, worldId in worldIds do
            stage.free(rest, worldId)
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
