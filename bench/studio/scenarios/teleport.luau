-- A player moves to another server. A real `TeleportService:TeleportAsync` needs a second place in
-- the experience (Studio tests teleports between places of one experience only); when there is
-- none, the move is played inside this playtest: the departure saves and releases the record in
-- one write, as a game does before it teleports, and a second instance of the game, on another
-- job id over the same storage, plays the arrival server and loads it with the arrival context
-- the departure handed over. The arrival must find the record free at once, with every change.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local waitForPlayers = require("../waitForPlayers")

local BALANCE = StudioFormat.STUDIO_COINS + 4242

local function handoff(stage: StudioTypes.Stage): StudioTypes.Verdict
    local places = #stage.engine.placeIds()
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game = stage.game
    local playerData = game.playerData
    local id = ids[1]
    playerData.update(id, game.coins, function(): StudioTypes.Coins?
        return { balance = BALANCE }
    end)
    local session = playerData.host.sessionOf(playerData.host.recordOf(id))
    if session == nil then
        return { ok = false, detail = "no session held for the player", facts = {} }
    end
    -- What the departure hands over in the teleport data: where the player comes from, nothing of
    -- value (requirement E9).
    local context = { from = game.services.server.jobId, session = session.sessionId }
    local departed = playerData.releaseAsync(session)
    local clock = game.services.clocks.clock
    local started = clock()
    local arrival = game.makeArrival(nil)
    local loaded = arrival.loadAsync(id)
    local seconds = math.round((clock() - started) * 100) / 100
    local facts: { [string]: StudioTypes.Fact } = {
        places = places,
        departed = departed,
        arrivalSeconds = seconds,
        from = if context.from ~= "" then "set" else "empty",
    }
    if departed ~= "Saved" then
        return { ok = false, detail = `the departure ended {departed}`, facts = facts }
    end
    if not loaded.ok then
        return { ok = false, detail = `the arrival could not load: {loaded.reason}`, facts = facts }
    end
    local coins = arrival.read(id, game.coins)
    arrival.releaseAsync(loaded.value)
    if coins == nil or coins.balance ~= BALANCE then
        return { ok = false, detail = "the arrival did not get the last change", facts = facts }
    end
    if seconds > StudioFormat.ARRIVAL_SECONDS then
        return { ok = false, detail = "the arrival waited for a record that was free", facts = facts }
    end
    return { ok = true, detail = "the record moved with every change, and the arrival did not wait", facts = facts }
end

local scenario: StudioTypes.Scenario = {
    name = "teleport",
    proves = "A player who moves server arrives with every change and finds the record free at once.",
    plan = {
        { kind = "start", clients = 1 },
        { kind = "configure" },
        { kind = "phase", phase = "handoff", seconds = 60 },
        { kind = "stop" },
    },
    phases = { handoff = handoff },
}

return scenario
