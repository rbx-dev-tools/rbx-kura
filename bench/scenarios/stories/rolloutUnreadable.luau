-- The rollout key of a two-step deployment cannot be read on one server (requirement S3, design
-- 30.5): its reads fail for two to five minutes, longer than the two minutes after which its
-- `rolloutSwitch` answers nil, and the pair of the new build is switched on meanwhile. That server
-- keeps the pair it last wrote until a read succeeds; the others write the new pair once they see
-- it. No write may go out in a pair above the newest one switched on, and the old build never meets
-- a record it cannot read before that pair is on.
local GameTypes = require("../../game/GameTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

local FIRST, LAST = 1001, 1008
local MOVES: { string } = { "gift", "trade", "depositCoins", "earn" }

-- Players change server and move value for `count` rounds.
local function play(stage: ScenarioTypes.Stage, names: { string }, count: number)
    local random, platform = stage.random, stage.platform
    for _ = 1, count do
        stage.sleep(random.range(5, 30))
        local userId = random.integer(FIRST, LAST)
        local from = platform.whereIs(userId)
        local to = names[random.integer(1, #names)]
        if from == nil then
            platform.join(userId, to)
        elseif to ~= from then
            platform.leave(userId)
            stage.sleep(random.range(0, 3))
            platform.join(userId, to)
        end
        local actor = random.integer(FIRST, LAST)
        local where = platform.whereIs(actor)
        if where ~= nil then
            local args: GameTypes.ActionArgs = { other = random.integer(FIRST, LAST) }
            stage.act(where, actor, MOVES[random.integer(1, #MOVES)], args)
        end
    end
end

local scenario: ScenarioTypes.Scenario = {
    name = "rolloutUnreadable",
    summary = "During a two-step rollout one server of the new build cannot read the rollout key for two to "
        .. "five minutes, while the pair of the new build is switched on: it keeps the pair it wrote until it "
        .. "reads the key again.",
    proves = { "S3" },
    needs = { "twoStep" },
    lossless = false,
    run = function(stage)
        local old = createBuild({ name = "old", migrations = { "stamp" }, serializers = 1, rollout = "twoStep" })
        local new =
            createBuild({ name = "new", migrations = { "stamp", "season" }, serializers = 2, rollout = "twoStep" })
        stage.tools.rollOut(old)
        stage.server("A", nil, old)
        stage.server("B1", nil, new)
        stage.server("B2", nil, new)
        joinMany(stage, "A", FIRST, 4)
        joinMany(stage, "B1", FIRST + 4, 4)
        stage.sleep(stage.random.range(30, 90))
        play(stage, { "A", "B1", "B2" }, 6)

        -- B1 can no longer read the rollout key; the others still can.
        local restore = stage.world.faults.add({ kind = "error", server = "B1", key = "rollout" })
        local outage = stage.random.range(130, 300)
        local before = stage.random.range(10, outage - 10)
        stage.sleep(before)
        stage.tools.rollOut(new)
        play(stage, { "A", "B1", "B2" }, 4)
        stage.sleep(math.max(outage - before - 60, 0))
        restore()
        stage.sleep(stage.random.range(40, 70))

        -- The old server is drained once every server writes the new pair.
        replaceServer(stage, "A", "B1", FIRST, LAST)
        play(stage, { "B1", "B2" }, 6)
        stage.sleep(200)
    end,
}

return scenario
