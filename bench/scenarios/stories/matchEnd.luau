-- The end of a match, as a production game saw it (roworld, credited in requirements section 0):
-- drops when a 50-player match ends, every player paying and saving while all of them leave, and
-- when a new match server reads 50 records at once. The fake's server budget follows the players
-- connected (60 + 40 a minute each, at most three minutes of it held), so it shrinks as they leave
-- while their releases are still to be sent, and a fresh server starts with 120 of each type.
-- That alone throttles nothing on the fake (a release costs one UpdateAsync and one
-- SetIncrementAsync, and 180 remain with no player), so both bursts also meet what the game logged
-- at busy times: `TooManyRequests` on a share of the calls, which the library waits on as a
-- throttle of the experience (`classifyThrottle`) without knowing whether the write landed.
local ScenarioTypes = require("../ScenarioTypes")

local FIRST = 1001
local LAST = 1050
-- The share of the calls of a burst the service turns back, and how long after the burst it does.
local TOO_MANY_CHANCE = 0.3
local TOO_MANY_AFTER_SECONDS = 20

-- Turns back `TOO_MANY_CHANCE` of the calls of `ops` on `server` with the text the game logged,
-- until the function it returns is called.
local function tooManyRequests(stage: ScenarioTypes.Stage, server: string, ops: { string }): () -> ()
    local removers: { () -> () } = {}
    for _, op in ops do
        table.insert(
            removers,
            stage.world.faults.add({
                kind = "error",
                op = op,
                server = server,
                chance = TOO_MANY_CHANCE,
                message = `DataStoreService: TooManyRequests: Too many requests, try again later. API: {op}`,
            })
        )
    end
    return function()
        for _, remove in removers do
            remove()
        end
    end
end

local scenario: ScenarioTypes.Scenario = {
    name = "matchEnd",
    summary = "Fifty players join a fresh server within seconds and play a match; at its end each one "
        .. "earns and buys, and all leave within seconds while the server's budget shrinks with them; "
        .. "the fifty then join a new match server at once, which loads fifty records together.",
    proves = { "E1", "E2", "E3", "P4" },
    needs = {},
    lossless = true,
    run = function(stage)
        stage.server("A")
        for userId = FIRST, LAST do
            stage.platform.join(userId, "A")
            stage.sleep(stage.random.range(0, 0.1))
        end
        -- The match: every player earns now and then.
        local ends = stage.world.scheduler.now() + stage.random.range(120, 300)
        while stage.world.scheduler.now() < ends do
            stage.sleep(stage.random.range(15, 40))
            for userId = FIRST, LAST do
                stage.act("A", userId, "earn")
            end
        end
        -- The end of the match: each player is paid and buys, then everyone leaves.
        local calmA = tooManyRequests(stage, "A", { "GetAsync", "SetAsync", "UpdateAsync" })
        for userId = FIRST, LAST do
            stage.act("A", userId, "earn")
            stage.platform.purchase(userId)
            stage.sleep(stage.random.range(0, 0.05))
        end
        for userId = FIRST, LAST do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 0.1))
        end
        -- The next match, on a server started for it, while some releases may still be in flight.
        stage.server("B")
        local calmB = tooManyRequests(stage, "B", { "GetAsync", "SetAsync", "UpdateAsync" })
        for userId = FIRST, LAST do
            stage.platform.join(userId, "B")
        end
        stage.sleep(TOO_MANY_AFTER_SECONDS)
        calmA()
        calmB()
        stage.sleep(stage.random.range(60, 180))
        for userId = FIRST, LAST do
            stage.act("B", userId, "earn")
        end
        stage.sleep(300)
    end,
}

return scenario
