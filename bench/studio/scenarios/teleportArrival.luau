-- The `arrive` phase of the `teleport` scenario, on the arrival server: nobody configures it,
-- `arriveFromTeleport` starts it when a player comes with the run in the teleport data. The
-- record must be loaded at once, since the departure released it before sending the player, and
-- hold the coins the departure saved. It measures how long the player waited, on the machine's
-- clock that both servers share, then releases the record so the cleanup leaves nothing behind.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local findEvent = require("../findEvent")
local readStored = require("../readStored")
local readTeleportNote = require("../readTeleportNote")
local waitForPlayers = require("../waitForPlayers")

local function round(value: number): number
    return math.round(value * 100) / 100
end

local function teleportArrival(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the teleported player was not loaded in time", facts = {} }
    end
    local game, engine = stage.game, stage.engine
    local clock = game.services.clocks.clock
    local id = ids[1]
    local note = readTeleportNote(engine.joinData(id))
    local loaded = findEvent(game.events, "loaded", id)
    local facts: { [string]: StudioTypes.Fact } = { storage = game.storage, player = id }
    if note == nil or loaded == nil then
        return { ok = false, detail = "the player came without the run in the teleport data", facts = facts }
    end
    local loadSeconds = round(loaded.at - game.startedAt)
    local loadedAt = engine.wallMillis() - (clock() - loaded.at) * 1000
    facts.loadSeconds = loadSeconds
    facts.waitSeconds = round((loadedAt - note.askedAt) / 1000)
    facts.afterSendSeconds = round((loadedAt - note.sentAt) / 1000)
    local coins = game.playerData.read(id, game.coins)
    facts.balance = if coins ~= nil then coins.balance else "none"

    local session = game.playerData.sessionOf(id)
    if session == nil then
        return { ok = false, detail = "the arrival holds no session", facts = facts }
    end
    local releasing = clock()
    local released = game.playerData.releaseAsync(session)
    facts.release = released
    facts.releaseSeconds = round(clock() - releasing)
    local stored = readStored(game, id)

    if game.storage ~= "real" then
        return { ok = false, detail = "the arrival did not reach the data stores", facts = facts }
    elseif coins == nil or coins.balance ~= StudioFormat.TELEPORT_BALANCE then
        return { ok = false, detail = "the arrival did not get the last change", facts = facts }
    elseif loadSeconds > StudioFormat.ARRIVAL_SECONDS then
        return { ok = false, detail = "the arrival waited for a record that was free", facts = facts }
    elseif released ~= "Saved" or stored.holder ~= nil then
        return { ok = false, detail = "the arrival did not release the record", facts = facts }
    end
    return { ok = true, detail = "the record arrived with every change, at once", facts = facts }
end

return teleportArrival
