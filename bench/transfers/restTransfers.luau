-- Brings a run to rest, the same way for every scenario: the servers still running release what
-- they hold and stop, the frozen ones never come back, and a fresh server then loads every
-- record, lets the transfers finish, and releases. Loading is what delivers an outbox whose
-- server is gone and credits an inbox, so the final state is what the keys hold once everybody
-- has come back once. Returns whether nothing was left on its way.
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local readStored = require("./readStored")

local ROUNDS = 4
local RELEASE_SECONDS = 40
local LOAD_SECONDS = 130
local SETTLE_SECONDS = 400

local function userOf(key: string): number?
    return tonumber(string.match(key, "^u(%d+)$"))
end

-- Whether the keys hold nothing to deliver or to credit, and whether nobody holds them.
local function quiet(stage: TransferTypes.Stage): (boolean, boolean)
    local settled, free = true, true
    for _, one in readStored(stage.world, {}) do
        settled = settled and next(one.outbox) == nil and next(one.inbox) == nil
        free = free and one.record.meta.owner.sessionId == nil
    end
    return settled, free
end

local function waitFor(stage: TransferTypes.Stage, seconds: number, done: () -> boolean): boolean
    local waited = 0
    while not done() and waited < seconds do
        stage.sleep(1)
        waited += 1
    end
    return done()
end

local function restTransfers(stage: TransferTypes.Stage): boolean
    local world = stage.world
    -- By index: a clone of the list would lose the generic calls of the orders module (old solver).
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        if node.server.status() == "running" then
            for userId in table.clone(node.sessions) do
                stage.leave(node, userId)
            end
        end
    end
    stage.sleep(RELEASE_SECONDS)
    -- By index: a clone of the list would lose the generic calls of the orders module (old solver).
    for index = 1, #stage.nodes do
        local node = stage.nodes[index]
        node.server.crash()
    end

    for round = 1, ROUNDS do
        local rest = stage.node(`rest{round}`)
        local users: { number } = {}
        for _, key in world.backend.keys(TransferFormat.PLAYER_STORE) do
            local userId = userOf(key)
            if userId ~= nil then
                table.insert(users, userId)
                stage.join(rest, userId)
            end
        end
        waitFor(stage, LOAD_SECONDS, function(): boolean
            for _, userId in users do
                if rest.sessions[userId] == nil then
                    return false
                end
            end
            return true
        end)
        waitFor(stage, SETTLE_SECONDS, function(): boolean
            return (quiet(stage))
        end)
        for _, userId in users do
            stage.leave(rest, userId)
        end
        waitFor(stage, RELEASE_SECONDS, function(): boolean
            local _, free = quiet(stage)
            return free
        end)
        rest.server.crash()
        local settled, free = quiet(stage)
        if settled and free then
            return true
        end
    end
    return false
end

return restTransfers
