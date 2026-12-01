-- A player moves to another place of the experience through the library's `teleportAsync`
-- (requirement E9), with a real `TeleportService:TeleportAsync`. Studio teleports between places
-- of one experience in a Test session, and opens the published version of the destination: the
-- arrival place is this same place file, published to the second place of the test experience.
--
-- `refused`: a teleport to a place of no experience fails, and the player stays on this server
-- with a session held and every change. `send`: the departure saves and releases in one write,
-- then sends the player with the run in the teleport data (nothing of value). `arrive` runs on the
-- arrival server by itself (`arriveFromTeleport`) and sends its verdict to the sink.
local PlayerDataTypes = require("../../../src/PlayerDataTypes")
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local encodeVerdict = require("../encodeVerdict")
local readStored = require("../readStored")
local teleportArrival = require("./teleportArrival")
local waitForPlayers = require("../waitForPlayers")
local waitUntil = require("../../libraries/waitUntil")

local REFUSED_BALANCE = StudioFormat.STUDIO_COINS + 1111

local function seconds(since: number, clock: () -> number): number
    return math.round((clock() - since) * 100) / 100
end

local function setCoins(game: StudioTypes.TestGame, id: number, balance: number): boolean
    return game.playerData.update(id, game.coins, function(): StudioTypes.Coins?
        return { balance = balance }
    end).ok
end

local function refused(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game, engine = stage.game, stage.engine
    local services = game.services
    local id = ids[1]
    if table.find(engine.placeIds(), StudioFormat.MISSING_PLACE_ID) ~= nil then
        return { ok = false, detail = "the made-up place id is a place of the experience", facts = {} }
    end
    if not setCoins(game, id, REFUSED_BALANCE) then
        return { ok = false, detail = "the change before the teleport was refused", facts = {} }
    end
    local initFailed: string? = nil
    engine.onTeleportFailed(function(userId: number, message: string)
        if userId == id then
            initFailed = message
        end
    end)
    local started = services.clocks.clock()
    local result = game.playerData.teleportAsync(id, function()
        local now = engine.wallMillis()
        engine.teleport(StudioFormat.MISSING_PLACE_ID, id, { studioRun = stage.runId, askedAt = now, sentAt = now })
    end)
    local facts: { [string]: StudioTypes.Fact } = {
        storage = game.storage,
        answer = if result.ok then "sent" else result.reason,
        teleportSeconds = seconds(started, services.clocks.clock),
    }
    if result.ok then
        -- Sent, and failed after the release: the game loads the record again (design 23.1).
        waitUntil(services.tasks.wait, services.clocks.clock, StudioFormat.TELEPORT_FAILED_SECONDS, 0.25, function()
            return initFailed ~= nil
        end)
        facts.initFailed = initFailed or "none"
        local reloaded = game.playerData.loadAsync(id)
        facts.reload = if reloaded.ok then "loaded" else reloaded.reason
    end
    local session: PlayerDataTypes.Session? = game.playerData.sessionOf(id)
    local coins = game.playerData.read(id, game.coins)
    local stored = readStored(game, id)
    facts.present = table.find(engine.playerIds(), id) ~= nil
    facts.storedBalance = stored.balance or "none"
    if session == nil then
        return { ok = false, detail = "the player has no session after the failed teleport", facts = facts }
    elseif not facts.present then
        return { ok = false, detail = "the player left the server", facts = facts }
    elseif coins == nil or coins.balance ~= REFUSED_BALANCE or stored.balance ~= REFUSED_BALANCE then
        return { ok = false, detail = "the change made before the teleport was lost", facts = facts }
    elseif stored.holder ~= session.sessionId then
        return { ok = false, detail = "the stored record is not held by the player's session", facts = facts }
    end
    return { ok = true, detail = "the teleport failed, the player stayed with the record held", facts = facts }
end

local function send(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game, engine = stage.game, stage.engine
    local services = game.services
    local clock = services.clocks.clock
    local id = ids[1]
    local places = engine.placeIds()
    local destination: number? = nil
    for _, placeId in places do
        if placeId ~= services.server.placeId then
            destination = placeId
        end
    end
    if destination == nil then
        return { ok = false, detail = "the experience has no second place", facts = { places = #places } }
    end
    local target: number = destination
    if not setCoins(game, id, StudioFormat.TELEPORT_BALANCE) then
        return { ok = false, detail = "the change before the teleport was refused", facts = {} }
    end
    local initFailed: string? = nil
    engine.onTeleportFailed(function(userId: number, message: string)
        if userId == id then
            initFailed = message
        end
    end)
    local askedAt = engine.wallMillis()
    local started = clock()
    local sentAfter = -1
    local result = game.playerData.teleportAsync(id, function()
        sentAfter = seconds(started, clock)
        engine.teleport(target, id, { studioRun = stage.runId, askedAt = askedAt, sentAt = engine.wallMillis() })
    end)
    local facts: { [string]: StudioTypes.Fact } = {
        storage = game.storage,
        places = #places,
        answer = if result.ok then "sent" else result.reason,
        saveAndReleaseSeconds = sentAfter,
        teleportSeconds = seconds(started, clock),
    }
    if not result.ok then
        return { ok = false, detail = `the teleport was refused: {result.reason}`, facts = facts }
    end
    -- In a solo playtest the server goes away with its only player: the runner reads this line
    -- from the sink, since the phase may never end.
    local sent: StudioTypes.Verdict = { ok = true, detail = "saved and released, then sent", facts = facts }
    engine.report(`{StudioFormat.LOG_PREFIX} {stage.runId} teleport sent {encodeVerdict(services, sent)}`)
    waitUntil(services.tasks.wait, clock, StudioFormat.TELEPORT_LEAVE_SECONDS, 0.25, function()
        return initFailed ~= nil or table.find(engine.playerIds(), id) == nil
    end)
    facts.leftSeconds = seconds(started, clock)
    if initFailed ~= nil or table.find(engine.playerIds(), id) ~= nil then
        -- Sent, and refused after the release (a multiplayer playtest refuses every teleport): the
        -- game loads the record again here, which is free (design 23.1).
        facts.initFailed = initFailed or "none"
        local reloaded = game.playerData.loadAsync(id)
        local coins = game.playerData.read(id, game.coins)
        facts.reload = if reloaded.ok then "loaded" else reloaded.reason
        facts.heldAgain = reloaded.ok and coins ~= nil and coins.balance == StudioFormat.TELEPORT_BALANCE
        return { ok = false, detail = "the teleport did not happen; the record was loaded again here", facts = facts }
    end
    local stored = readStored(game, id)
    if stored.balance ~= StudioFormat.TELEPORT_BALANCE then
        return { ok = false, detail = "the record does not hold the last change", facts = facts }
    elseif game.playerData.sessionOf(id) ~= nil then
        return { ok = false, detail = "this server still holds a session", facts = facts }
    end
    return { ok = true, detail = "saved and released, then sent; the player left", facts = facts }
end

local scenario: StudioTypes.Scenario = {
    name = "teleport",
    proves = "teleportAsync sends a player only once saved and released, and the arrival place loads every change at once; a teleport that fails leaves the player here with the record held.",
    -- Solo: a multiplayer playtest refuses every teleport on the client (requirements, section 0).
    -- The send ends the playtest of this place and Studio opens the arrival place in its stead.
    plan = {
        { kind = "solo" },
        { kind = "configure" },
        { kind = "phase", phase = "refused", seconds = 90 },
        { kind = "phase", phase = "send", seconds = 120 },
        { kind = "sink", phase = "sent" },
        { kind = "sink", phase = "arrive" },
        { kind = "soloStop" },
    },
    phases = { refused = refused, send = send, arrive = teleportArrival },
}

return scenario
