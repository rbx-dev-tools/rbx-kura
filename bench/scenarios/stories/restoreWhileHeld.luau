local ScenarioTypes = require("../ScenarioTypes")
local joinMany = require("../joinMany")

-- Seconds past the first UTC hour of the run, when the key of a record keeps a second version.
local PAST_THE_HOUR = 3700
-- Tries of a restore refused while nobody plays: a lease left by the crash runs out between them.
local QUIET_TRIES = 5

local scenario: ScenarioTypes.Scenario = {
    name = "restoreWhileHeld",
    summary = "An admin restores three players to the version their key kept an hour earlier while "
        .. "they play on one server, move to another, join again at the instant of the restore, or "
        .. "were on a server that crashed, then once nobody plays: a record a live session holds is "
        .. "never taken, a session older than the restore never writes over it, and nothing is "
        .. "granted twice.",
    proves = { "X2", "P1" },
    needs = { "restore", "teleport" },
    lossless = false,
    run = function(stage)
        local a = stage.server("A")
        stage.server("B")
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(30, 120))
        for userId = 1001, 1003 do
            stage.platform.leave(userId)
        end
        -- Away until the next UTC hour: their keys then keep the version of the hour before.
        stage.sleep(PAST_THE_HOUR - stage.world.scheduler.now() + stage.random.range(0, 60))
        joinMany(stage, "A", 1001, 3)
        stage.sleep(stage.random.range(20, 60))

        -- Held here, then on another server: refused both times.
        stage.tools.restore(1001)
        stage.platform.teleport(1001, "B")
        stage.sleep(stage.random.range(1, 8))
        stage.tools.restore(1001)
        -- Leaves, and joins again as the restore runs: one of the two gets the record.
        stage.platform.leave(1001)
        stage.sleep(stage.random.range(0, 3))
        stage.platform.join(1001, if stage.random.chance(0.5) then "A" else "B")
        stage.tools.restore(1001)
        stage.sleep(stage.random.range(5, 30))

        -- The server crashes while it holds records; the others leave. A restore is refused while
        -- the crashed session's lease lasts, and while a credit waits in the key (`Busy`).
        a.crash()
        for userId = 1001, 1003 do
            stage.platform.leave(userId, stage.platform.whereIs(userId) == "A")
        end
        stage.sleep(stage.random.range(5, 20))
        for userId = 1001, 1003 do
            for try = 1, QUIET_TRIES do
                if stage.tools.restore(userId) then
                    break
                elseif try == 2 then
                    -- A short session alone delivers what waits in the key, and decides a
                    -- transaction the crash left pending; a restore then finds nothing on its way.
                    stage.platform.join(userId, "B")
                    stage.waitServed(userId, "B", 120)
                    stage.sleep(stage.random.range(15, 30))
                    stage.platform.leave(userId)
                end
                stage.sleep(stage.random.range(10, 30))
            end
        end
        -- The next load plays the restored data.
        joinMany(stage, "B", 1001, 3)
        stage.sleep(120)
    end,
}

return scenario
