-- The story of the shared scenarios (requirement P6, design 34): eight players on three servers
-- earn coins, then use the shared values of the game as `actions` draws them (a list, so a name
-- written twice is drawn twice as often), while the writes of the shared keys fail before or
-- after they land, a server crashes, and another is frozen with its players gone elsewhere. At the
-- end every player comes back to a fresh server long enough for what waits in their record to be
-- sent and answered, and leaves.
local ScenarioTypes = require("./ScenarioTypes")
local joinMany = require("./joinMany")

local FIRST_PLAYER, PLAYERS = 1001, 8
local NAMES = { "A", "B", "C" }
local PLAY_SECONDS = 240
local ACT_GAP_SECONDS = 0.5
-- When the write faults are in force, when C crashes, when B is frozen and thawed.
local FAULTS_FROM, FAULTS_TO = 40, 140
local CRASH_AT = 90
local FREEZE_AT, THAW_AT = 160, 200
local FAULT_CHANCE = 0.25
local SETTLE_SECONDS = 90

local function runSharedStory(stage: ScenarioTypes.Stage, actions: { string }, faultChance: number?)
    local chance = faultChance or FAULT_CHANCE
    local layout = stage.adapter.shared
    assert(layout ~= nil, "the shared scenarios need an adapter with a shared layout")
    for _, name in NAMES do
        stage.server(name)
    end
    for index, name in NAMES do
        local first = FIRST_PLAYER + (index - 1) * 3
        joinMany(stage, name, first, math.min(3, FIRST_PLAYER + PLAYERS - first))
    end
    local function act(userId: number, action: string, text: string?)
        local server = stage.platform.whereIs(userId)
        local running = if server ~= nil then stage.world.findServer(server) else nil
        if server ~= nil and running ~= nil and running.status() == "running" then
            stage.act(server, userId, action, if text ~= nil then { text = text } else nil)
        end
    end
    for _ = 1, 4 do
        for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
            act(userId, "earn")
        end
        stage.sleep(1)
    end

    local restores: { () -> () } = {}
    local frozen: { number } = {}
    local elapsed = 0
    while elapsed < PLAY_SECONDS do
        stage.sleep(ACT_GAP_SECONDS)
        elapsed += ACT_GAP_SECONDS
        local actor = stage.random.integer(FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1)
        if stage.random.chance(0.15) then
            act(actor, "earn")
        else
            act(actor, "shared", actions[stage.random.integer(1, #actions)])
        end
        if elapsed == FAULTS_FROM then
            for _, store in { layout.guild.store, layout.eggs.store } do
                table.insert(
                    restores,
                    stage.world.faults.add({ kind = "error", op = "UpdateAsync", store = store, chance = chance })
                )
                table.insert(
                    restores,
                    stage.world.faults.add({
                        kind = "committedError",
                        op = "UpdateAsync",
                        store = store,
                        chance = chance,
                    })
                )
            end
        elseif elapsed == FAULTS_TO then
            for _, restore in restores do
                restore()
            end
        elseif elapsed == CRASH_AT then
            local c = stage.world.findServer("C")
            if c ~= nil then
                c.crash()
            end
            for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
                if stage.platform.whereIs(userId) == "C" then
                    stage.platform.leave(userId, true)
                    stage.platform.join(userId, "A")
                end
            end
        elseif elapsed == FREEZE_AT then
            local b = stage.world.findServer("B")
            if b ~= nil then
                b.freeze()
            end
            for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
                if stage.platform.whereIs(userId) == "B" then
                    stage.platform.leave(userId, true)
                    stage.platform.join(userId, "A")
                    table.insert(frozen, userId)
                end
            end
        elseif elapsed == THAW_AT then
            local b = stage.world.findServer("B")
            if b ~= nil and b.status() == "frozen" then
                b.thaw()
                for _, gone in frozen do
                    stage.platform.notice(gone, "B")
                end
            end
        end
    end

    -- Every player comes back to a fresh server, stays while their intents are answered, leaves.
    stage.sleep(30)
    stage.server("D")
    for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
        if stage.platform.whereIs(userId) ~= nil then
            stage.platform.leave(userId)
        end
    end
    stage.sleep(10)
    for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
        stage.platform.join(userId, "D")
    end
    stage.sleep(SETTLE_SECONDS)
    for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
        stage.platform.leave(userId)
    end
    stage.sleep(60)
end

return runSharedStory
