-- A test place under `freshOnJoin` (A34): players who played on a live server join the test
-- servers and start from the defaults, are teleported between them (some teleports fail and the
-- player is loaded again where they are) and keep everything, then leave, rejoin and start fresh
-- again. A fresh join is judged by `checkFreshJoins`; what a teleport keeps, by the loss measure,
-- which only a fresh join resets.
local GameTypes = require("../../game/GameTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")
local joinMany = require("../joinMany")

local FIRST, COUNT = 1001, 6

local scenario: ScenarioTypes.Scenario = {
    name = "teleportFreshOnJoin",
    summary = "A test place with freshOnJoin: players who played on a live server join it and start "
        .. "from the defaults, keep everything through teleports between its servers, failed ones "
        .. "included, and start fresh again when they leave and join.",
    proves = { "A34", "E9", "P4" },
    needs = { "teleport", "freshOnJoin" },
    lossless = true,
    run = function(stage)
        local fresh = createBuild({ name = "test", freshOnJoin = true })
        stage.server("L")
        local names = { "A", "B", "C" }
        for _, name in names do
            stage.server(name, nil, fresh)
        end
        joinMany(stage, "L", FIRST, COUNT)
        stage.sleep(stage.random.range(60, 180))
        for userId = FIRST, FIRST + COUNT - 1 do
            stage.platform.leave(userId)
            stage.sleep(stage.random.range(0, 3))
            stage.platform.join(userId, names[stage.random.integer(1, #names)])
        end

        local function moves(count: number)
            for _ = 1, count do
                stage.sleep(stage.random.range(5, 50))
                local userId = stage.random.integer(FIRST, FIRST + COUNT - 1)
                local from = stage.platform.whereIs(userId)
                local to = names[stage.random.integer(1, #names)]
                if from ~= nil and to ~= from then
                    local fate: GameTypes.TeleportFate = if stage.random.chance(0.25)
                        then (if stage.random.chance(0.5) then "raise" else "initFailed")
                        else "arrive"
                    stage.platform.teleport(userId, to, fate)
                end
            end
        end
        moves(12)
        -- Two players leave and join again: a join, not an arrival, so they start fresh.
        for _ = 1, 2 do
            local userId = stage.random.integer(FIRST, FIRST + COUNT - 1)
            if stage.platform.whereIs(userId) ~= nil then
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(1, 30))
                stage.platform.join(userId, names[stage.random.integer(1, #names)])
            end
        end
        moves(8)
        stage.sleep(120)
    end,
}

return scenario
