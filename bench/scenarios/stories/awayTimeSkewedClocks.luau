local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

local FIRST_PLAYER, PLAYERS = 1001, 12
local PLAY_SECONDS = 600
local HOUR = 3600

-- Servers whose wall clocks are an hour apart: a time away read from `written.at`, or from any
-- server's `os.time`, would be off by an hour, and `checkAwayTimes` judges every load against the
-- stamps the data store service gave its writes (A20). Players leave and come back on any server,
-- coins are given to players who are away (deposits in their inbox, which must not shorten their
-- time away), and one server crashes: its players are taken over, their time away over by one
-- renewal period at most.
local scenario: ScenarioTypes.Scenario = {
    name = "awayTimeSkewedClocks",
    summary = "Players leave and come back on servers whose clocks are an hour apart, receive gifts "
        .. "while away, and lose their server to a crash; each load is told its time away.",
    proves = { "A20" },
    needs = { "awayTime", "transfers" },
    lossless = false,
    run = function(stage)
        local random = stage.random
        stage.world.history.record({ kind = "awayWatch" })
        local servers = { "A", "B", "C" }
        local offsets = { A = 0, B = HOUR, C = -HOUR }
        for _, name in servers do
            stage.server(name, { clock = { offset = offsets[name], drift = random.range(-0.001, 0.001) } })
        end
        joinMany(stage, "A", FIRST_PLAYER, 4)
        joinMany(stage, "B", FIRST_PLAYER + 4, 4)
        joinMany(stage, "C", FIRST_PLAYER + 8, 4)

        local function running(): { string }
            local names: { string } = {}
            for _, name in servers do
                local server = stage.world.findServer(name)
                if server ~= nil and server.status() == "running" then
                    table.insert(names, name)
                end
            end
            return names
        end
        local function pick(list: { number }): number?
            return if #list > 0 then list[random.integer(1, #list)] else nil
        end
        local function present(): ({ number }, { number })
            local here: { number }, away: { number } = {}, {}
            for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
                table.insert(if stage.platform.whereIs(userId) ~= nil then here else away, userId)
            end
            return here, away
        end

        local crashAt = random.range(200, 350)
        local crashed = false
        local elapsed = 0
        while elapsed < PLAY_SECONDS do
            stage.sleep(1)
            elapsed += 1
            local here, away = present()
            local leaving = if random.chance(0.04) then pick(here) else nil
            if leaving ~= nil then
                stage.platform.leave(leaving)
            end
            local coming = if random.chance(0.04) then pick(away) else nil
            local open = running()
            if coming ~= nil and #open > 0 then
                stage.platform.join(coming, open[random.integer(1, #open)])
            end
            local giver, receiver = pick(here), pick(away)
            local at = if giver ~= nil then stage.platform.whereIs(giver) else nil
            if giver ~= nil and receiver ~= nil and at ~= nil and random.chance(0.06) then
                stage.act(at, giver, "gift", { other = receiver, amount = 1 })
            end
            if not crashed and elapsed >= crashAt then
                crashed = true
                local name = servers[random.integer(1, #servers)]
                local victim = stage.world.findServer(name)
                if victim ~= nil then
                    victim.crash()
                end
                local replacement = "D"
                stage.server(replacement, { clock = { offset = random.range(-HOUR, HOUR) } })
                servers[table.find(servers, name) or 1] = replacement
                for userId = FIRST_PLAYER, FIRST_PLAYER + PLAYERS - 1 do
                    if stage.platform.whereIs(userId) == name then
                        stage.platform.leave(userId, true)
                        stage.platform.join(userId, replacement)
                    end
                end
            end
        end
        -- Everyone comes back once more, so every record is loaded after its last departure.
        local _, away = present()
        local open = running()
        for _, userId in away do
            stage.platform.join(userId, open[random.integer(1, #open)])
            stage.sleep(random.range(0.5, 3))
        end
        stage.sleep(200)
    end,
}

return scenario
