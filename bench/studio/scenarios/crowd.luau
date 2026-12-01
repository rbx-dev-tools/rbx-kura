-- Four clients are in when the game starts, so four loads start at once. Each player must get a
-- record of its own with the Studio start value, and nobody may be sent away.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local findEvent = require("../findEvent")
local waitForPlayers = require("../waitForPlayers")

local CLIENTS = 4

local function load(stage: StudioTypes.Stage): StudioTypes.Verdict
    local game = stage.game
    local started = game.services.clocks.clock()
    local ids = waitForPlayers(stage, CLIENTS)
    if ids == nil then
        return { ok = false, detail = `{CLIENTS} players were not loaded in time`, facts = {} }
    end
    local slowest = 0
    local keys: { [string]: boolean } = {}
    for _, id in ids do
        if findEvent(game.events, "kicked", id) ~= nil or findEvent(game.events, "lost", id) ~= nil then
            return { ok = false, detail = `player {id} was sent away`, facts = {} }
        end
        local coins = game.playerData.read(id, game.coins)
        if coins == nil or coins.balance ~= StudioFormat.STUDIO_COINS then
            return { ok = false, detail = `player {id} did not start with the Studio value`, facts = {} }
        end
        local name = game.playerData.nameOf(id)
        keys[name.store .. "/" .. name.key] = true
        local loaded = findEvent(game.events, "loaded", id)
        if loaded ~= nil then
            slowest = math.max(slowest, loaded.at)
        end
    end
    local distinct = 0
    for _ in keys do
        distinct += 1
    end
    if distinct ~= CLIENTS then
        return { ok = false, detail = "two players share a record", facts = {} }
    end
    -- The game was created just before this phase, so the loads began at about `stage.memo.since`.
    local facts: { [string]: StudioTypes.Fact } = {
        players = #ids,
        lastLoadSeconds = math.round((slowest - stage.memo.since) * 100) / 100,
        waitedSeconds = math.round((game.services.clocks.clock() - started) * 100) / 100,
    }
    return { ok = true, detail = `{CLIENTS} players loaded at once, each with a record of its own`, facts = facts }
end

local scenario: StudioTypes.Scenario = {
    name = "crowd",
    proves = "Four players loading at the same moment each get their own record, and none is sent away.",
    plan = {
        { kind = "start", clients = CLIENTS },
        { kind = "configure" },
        { kind = "phase", phase = "load", seconds = 90 },
        { kind = "stop" },
    },
    phases = { load = load },
}

return scenario
