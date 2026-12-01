-- A client leaves while a save of its record is on its way to a slow data store: every write waits
-- `SLOW_SECONDS` before it is sent. The release must follow the save in flight, not overtake it
-- nor drop it, and the record must end released, holding the last change.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local findEvent = require("../findEvent")
local readStored = require("../readStored")
local waitForPlayers = require("../waitForPlayers")
local waitForReleases = require("../waitForReleases")
local waitUntil = require("../../libraries/waitUntil")

local BALANCE = StudioFormat.STUDIO_COINS + 777

local function change(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game = stage.game
    local id = ids[1]
    game.slow.seconds = StudioFormat.SLOW_SECONDS
    local updated = game.playerData.update(id, game.coins, function(): StudioTypes.Coins?
        return { balance = BALANCE }
    end)
    if not updated.ok then
        return { ok = false, detail = "the update was refused", facts = {} }
    end
    stage.memo.ids = ids
    stage.memo.expected[id] = BALANCE
    stage.memo.since = game.services.clocks.clock()
    game.services.tasks.spawn(function()
        stage.memo.notes.saveOutcome = game.playerData.saveAsync(id)
    end)
    local services = game.services
    local sent = waitUntil(services.tasks.wait, services.clocks.clock, 2, 0.05, function(): boolean
        return game.slow.inFlight > 0
    end)
    if not sent then
        return { ok = false, detail = "no write was in flight", facts = {} }
    end
    return { ok = true, detail = `a save of player {id} is in flight for {StudioFormat.SLOW_SECONDS} s`, facts = {} }
end

local function left(stage: StudioTypes.Stage): StudioTypes.Verdict
    local game = stage.game
    local id = stage.memo.ids[1]
    -- The runner starts this phase as soon as the client is gone: the save must still be on its
    -- way, or the departure did not overlap it and the scenario proves nothing.
    local overlapped = game.slow.inFlight > 0
    -- The save in flight, then the release, each slowed.
    local released = waitForReleases(stage, { id }, 2 * StudioFormat.SLOW_SECONDS + StudioFormat.RELEASE_SECONDS)
    game.slow.seconds = 0
    if not released then
        return { ok = false, detail = "the player who left was not released in time", facts = {} }
    end
    local event = findEvent(game.events, "released", id)
    local stored = readStored(game, id)
    local facts: { [string]: StudioTypes.Fact } = {
        overlapped = overlapped,
        saveOutcome = stage.memo.notes.saveOutcome or "none",
        released = if event ~= nil then event.how else "",
        seconds = if event ~= nil then math.round((event.at - stage.memo.since) * 100) / 100 else -1,
    }
    if not overlapped then
        return { ok = false, detail = "the client was gone after the save had landed", facts = facts }
    end
    if stored.holder ~= nil then
        return { ok = false, detail = `the record is still held by {stored.holder}`, facts = facts }
    end
    if stored.balance ~= BALANCE then
        return { ok = false, detail = `the record holds {stored.balance} instead of {BALANCE}`, facts = facts }
    end
    if stage.memo.notes.saveOutcome ~= "Saved" then
        return { ok = false, detail = "the save in flight did not end Saved", facts = facts }
    end
    return { ok = true, detail = "the save in flight landed, then the release; nothing lost", facts = facts }
end

local scenario: StudioTypes.Scenario = {
    name = "slowLeave",
    proves = "A player who leaves during a slow write loses nothing, and the record ends released.",
    plan = {
        { kind = "start", clients = 1 },
        { kind = "configure" },
        { kind = "phase", phase = "change", seconds = 60 },
        { kind = "leave", client = "client-1" },
        { kind = "phase", phase = "left", seconds = 120 },
        { kind = "stop" },
    },
    phases = { change = change, left = left },
}

return scenario
