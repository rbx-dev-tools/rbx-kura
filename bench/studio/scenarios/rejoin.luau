-- Two clients join, change their data, leave, and two clients join again. A local playtest never
-- gives a former user id to a new client (requirements, section 0), so the return of the two
-- players is the load of their records again on this server, as their next visit does, while the
-- two new clients must get records of their own.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local findEvent = require("../findEvent")
local readStored = require("../readStored")
local waitForPlayers = require("../waitForPlayers")
local waitForReleases = require("../waitForReleases")

local function change(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 2)
    if ids == nil then
        return { ok = false, detail = "two players were not loaded in time", facts = {} }
    end
    local game = stage.game
    for _, id in ids do
        local balance = StudioFormat.STUDIO_COINS + 100 * math.abs(id)
        local coins = game.playerData.update(id, game.coins, function(): StudioTypes.Coins?
            return { balance = balance }
        end)
        local profile = game.playerData.update(
            id,
            game.profile,
            function(data: StudioTypes.Profile): StudioTypes.Profile?
                return { visits = data.visits + 1, secret = data.secret }
            end
        )
        if not coins.ok or not profile.ok then
            return { ok = false, detail = `an update of player {id} was refused`, facts = {} }
        end
        stage.memo.expected[id] = balance
    end
    stage.memo.ids = ids
    stage.memo.since = game.services.clocks.clock()
    return { ok = true, detail = `players {table.concat(ids, ", ")} changed`, facts = { players = #ids } }
end

local function left(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = stage.memo.ids
    if not waitForReleases(stage, ids, StudioFormat.RELEASE_SECONDS) then
        return { ok = false, detail = "a player who left was not released in time", facts = {} }
    end
    local facts: { [string]: StudioTypes.Fact } = {}
    for _, id in ids do
        local released = findEvent(stage.game.events, "released", id)
        local stored = readStored(stage.game, id)
        if stored.holder ~= nil or stored.balance ~= stage.memo.expected[id] then
            return {
                ok = false,
                detail = `the record of {id} holds {stored.balance} held by {stored.holder}`,
                facts = {},
            }
        end
        if released ~= nil then
            facts[`released{id}`] = released.how
            facts[`seconds{id}`] = math.round((released.at - stage.memo.since) * 100) / 100
        end
    end
    return { ok = true, detail = "both records released with their data", facts = facts }
end

local function back(stage: StudioTypes.Stage): StudioTypes.Verdict
    local game = stage.game
    local newcomers = waitForPlayers(stage, 2, stage.memo.ids)
    if newcomers == nil then
        return { ok = false, detail = "the two new clients were not loaded in time", facts = {} }
    end
    for _, id in newcomers do
        local coins = game.playerData.read(id, game.coins)
        if coins == nil or coins.balance ~= StudioFormat.STUDIO_COINS then
            return { ok = false, detail = `the new player {id} did not get a record of its own`, facts = {} }
        end
    end
    for _, id in stage.memo.ids do
        local loaded = game.playerData.loadAsync(id)
        if not loaded.ok then
            return { ok = false, detail = `the record of {id} did not load again: {loaded.reason}`, facts = {} }
        end
        local coins = game.playerData.read(id, game.coins)
        local profile = game.playerData.read(id, game.profile)
        game.playerData.releaseAsync(loaded.value)
        if coins == nil or coins.balance ~= stage.memo.expected[id] or profile == nil or profile.visits ~= 1 then
            return { ok = false, detail = `the record of {id} came back changed`, facts = {} }
        end
    end
    return {
        ok = true,
        detail = "the data of both players came back, and the new clients got their own records",
        facts = { newcomers = table.concat(newcomers, ", ") },
    }
end

local scenario: StudioTypes.Scenario = {
    name = "rejoin",
    proves = "Players.PlayerAdded and PlayerRemoving with real clients load and release a record, and its data is kept for the next visit.",
    plan = {
        { kind = "start", clients = 2 },
        { kind = "configure" },
        { kind = "phase", phase = "change", seconds = 60 },
        { kind = "leave", client = "client-1" },
        { kind = "leave", client = "client-2" },
        { kind = "phase", phase = "left", seconds = 60 },
        { kind = "add", clients = 2 },
        { kind = "phase", phase = "back", seconds = 90 },
        { kind = "stop" },
    },
    phases = { change = change, left = left, back = back },
}

return scenario
