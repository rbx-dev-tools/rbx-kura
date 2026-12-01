local AdapterTypes = require("../../adapters/AdapterTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")

local FIRST_USER = 1001
local PLAYERS = 50
local HOLD_SECONDS = 3600

-- No game runs on this server: the records are held and nobody plays, so every write of the hour
-- is a renewal of the library, and the budgets are those of a server with fifty players.
local scenario: ScenarioTypes.Scenario = {
    name = "fullServerRenewals",
    summary = "A server holds the records of fifty players for an hour and nobody plays: every "
        .. "write is a renewal, under the request budgets of a full server.",
    proves = { "E10", "E3" },
    needs = {},
    lossless = true,
    run = function(stage)
        local server = stage.world.addServer("A")
        local history = stage.world.history
        local sessions: { AdapterTypes.Session } = {}
        stage.onServer("A", function()
            local library = stage.adapter.boot(server, { build = createBuild() })
            for userId = FIRST_USER, FIRST_USER + PLAYERS - 1 do
                server.playerJoined(userId)
                server.spawn(function()
                    local session = library.load(userId, {
                        onSave = function(result, saved, revision)
                            history.record({
                                kind = "save",
                                server = "A",
                                user = userId,
                                result = result,
                                value = saved,
                                id = revision,
                            })
                        end,
                        onSessionLost = function() end,
                        cancelled = function(): boolean
                            return false
                        end,
                    })
                    if session ~= nil then
                        table.insert(sessions, session)
                    end
                end)
            end
        end)
        -- The loads are over, and with them the burst of a server that fills at once.
        stage.sleep(60)
        history.record({ kind = "budgetStart", server = "A", amount = PLAYERS })
        stage.sleep(HOLD_SECONDS)
        history.record({ kind = "budgetEnd", server = "A", amount = #sessions })
        local released = 0
        stage.onServer("A", function()
            for _, session in sessions do
                server.spawn(function()
                    session.release()
                    released += 1
                end)
            end
            while released < #sessions do
                server.sleep(0.25)
            end
        end)
    end,
}

return scenario
