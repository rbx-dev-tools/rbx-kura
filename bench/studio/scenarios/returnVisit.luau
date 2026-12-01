-- The same player comes back in a later playtest and finds the data. A local playtest gives its
-- players the ids -1, -2... again each time (requirements, section 0), so player -1 of the second
-- playtest is the player -1 of the first; on the real data stores, its record persists between the
-- two. The first playtest changes the data and stops, which releases the record in `BindToClose`;
-- the second loads it at once, since it is free, with the change. It needs the real storage: a
-- memory world ends with its server.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local findEvent = require("../findEvent")
local waitForPlayers = require("../waitForPlayers")

local RETURN_BALANCE = StudioFormat.STUDIO_COINS + 777

local function change(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game = stage.game
    if game.storage ~= "real" then
        return { ok = false, detail = "a later visit needs the real data stores", facts = { storage = game.storage } }
    end
    local id = ids[1]
    local coins = game.playerData.update(id, game.coins, function(): StudioTypes.Coins?
        return { balance = RETURN_BALANCE }
    end)
    local profile = game.playerData.update(id, game.profile, function(data: StudioTypes.Profile): StudioTypes.Profile?
        return { visits = data.visits + 1, secret = data.secret }
    end)
    if not coins.ok or not profile.ok then
        return { ok = false, detail = "an update was refused", facts = {} }
    end
    return { ok = true, detail = `player {id} changed; the stop releases the record`, facts = { player = id } }
end

local function back(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game = stage.game
    local id = ids[1]
    local loaded = findEvent(game.events, "loaded", id)
    local coins = game.playerData.read(id, game.coins)
    local profile = game.playerData.read(id, game.profile)
    local facts: { [string]: StudioTypes.Fact } = {
        storage = game.storage,
        player = id,
        loadSeconds = if loaded ~= nil then math.round((loaded.at - game.startedAt) * 100) / 100 else -1,
        balance = if coins ~= nil then coins.balance else "none",
    }
    if coins == nil or coins.balance ~= RETURN_BALANCE or profile == nil or profile.visits ~= 1 then
        return { ok = false, detail = "the player did not find the data of the first playtest", facts = facts }
    elseif loaded == nil or loaded.at - game.startedAt > StudioFormat.ARRIVAL_SECONDS then
        return { ok = false, detail = "the load waited for a record the first playtest released", facts = facts }
    end
    return { ok = true, detail = "the player found the data of the first playtest, at once", facts = facts }
end

local scenario: StudioTypes.Scenario = {
    name = "returnVisit",
    proves = "A player who comes back in a later playtest, under the same user id, finds the data on the real data stores.",
    plan = {
        { kind = "start", clients = 1 },
        { kind = "configure" },
        { kind = "phase", phase = "change", seconds = 60 },
        { kind = "stop" },
        { kind = "start", clients = 1 },
        { kind = "configure" },
        { kind = "phase", phase = "back", seconds = 60 },
        { kind = "stop" },
    },
    phases = { change = change, back = back },
}

return scenario
