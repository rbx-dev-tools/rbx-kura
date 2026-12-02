-- A format change rolled out in two steps (requirement S3, design 30.5, the page "Deploying a
-- format change"). The old build stores the game's slice with serializer entry 1 after the step `stamp`,
-- the pair (1, 1); the new build appends serializer entry 2 and the step `season`, which has a way back,
-- the pair (2, 2). Both write with `rollout = "twoStep"`, and the tool switches pairs on and off.
-- Players move between the builds all along, by teleports and rejoins, while the renewals of both
-- run, and value moves: earns, trades, gifts through the inbox to players anywhere, deposits.
local GameTypes = require("../../game/GameTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")
local replaceServer = require("../replaceServer")

local FIRST, LAST = 1001, 1008
local MOVES: { string } = { "gift", "trade", "depositCoins", "earn" }

-- Players hop between `names`: a teleport through the library, or a leave and a join within
-- seconds; a player some server sent away comes back on one of them. Each hop is followed by a
-- move of value asked of a player who is connected.
local function hop(stage: ScenarioTypes.Stage, names: { string }, count: number)
    local random, platform = stage.random, stage.platform
    for _ = 1, count do
        stage.sleep(random.range(5, 40))
        local userId = random.integer(FIRST, LAST)
        local from = platform.whereIs(userId)
        local to = names[random.integer(1, #names)]
        if from == nil then
            platform.join(userId, to)
        elseif to ~= from and random.chance(0.5) then
            platform.teleport(userId, to)
        else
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

-- Every player some server sent away comes back on one of `names`.
local function comeBack(stage: ScenarioTypes.Stage, names: { string })
    for userId = FIRST, LAST do
        if stage.platform.whereIs(userId) == nil then
            stage.platform.join(userId, names[stage.random.integer(1, #names)])
        end
    end
end

local scenario: ScenarioTypes.Scenario = {
    name = "twoStepRollout",
    summary = "A build that adds a serializer entry and a migration step with its way back rolls out in "
        .. "two steps next to the build before it, players moving between them: the switch off, "
        .. "on, the old servers drained, then a rollback.",
    proves = { "S3" },
    needs = { "twoStep" },
    lossless = false,
    run = function(stage)
        local old = createBuild({ name = "old", migrations = { "stamp" }, serializers = 1, rollout = "twoStep" })
        local new =
            createBuild({ name = "new", migrations = { "stamp", "season" }, serializers = 2, rollout = "twoStep" })
        -- The first time: the pair of the build that is live is switched on before anything else.
        stage.tools.rollOut(old)
        stage.server("A1", nil, old)
        stage.server("A2", nil, old)
        joinMany(stage, "A1", FIRST, 4)
        joinMany(stage, "A2", FIRST + 4, 4)
        stage.sleep(stage.random.range(30, 90))

        -- 1. The new build is published with its switch off: it writes the old pair, which the old
        -- build reads, so no load anywhere answers NewerData.
        stage.server("B1", nil, new)
        stage.server("B2", nil, new)
        hop(stage, { "A1", "A2", "B1", "B2" }, 14)

        -- 2. The switch of the new pair is turned on while old servers still run: once they see it,
        -- the new servers write the new pair, and an old server refuses those records with
        -- NewerData before the lock, writing nothing over them.
        stage.tools.rollOut(new)
        stage.sleep(stage.random.range(30, 60))
        hop(stage, { "A1", "A2", "B1", "B2" }, 12)

        -- 3. The old servers are drained: their players reconnect to new servers within seconds.
        replaceServer(stage, "A1", "B1", FIRST, LAST)
        replaceServer(stage, "A2", "B2", FIRST, LAST)
        comeBack(stage, { "B1", "B2" })
        hop(stage, { "B1", "B2" }, 6)

        -- 4. A rollback: the switch of the new pair is turned off and the old build comes back. Once
        -- the new servers see it they write the old pair through the way back of `season`, so every
        -- record they write again loads on the old build. A record still in the new pair is refused
        -- there until a new server writes it again: the players are on new servers when the
        -- rollback starts, so each record is written again before the old servers meet it.
        stage.tools.rollOut(new, old)
        stage.sleep(stage.random.range(40, 70))
        stage.server("A3", nil, old)
        stage.server("A4", nil, old)
        comeBack(stage, { "B1", "B2" })
        hop(stage, { "B1", "B2", "A3", "A4" }, 12)
        replaceServer(stage, "B1", "A3", FIRST, LAST)
        replaceServer(stage, "B2", "A4", FIRST, LAST)
        comeBack(stage, { "A3", "A4" })
        stage.sleep(200)
    end,
}

return scenario
