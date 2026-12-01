local AdapterTypes = require("../../adapters/AdapterTypes")
local ScenarioTypes = require("../ScenarioTypes")
local createBuild = require("../../game/createBuild")

local FIRST_USER = 1001
local PLAYERS = 50
local HOLD_SECONDS = 3600

-- `fullServerRenewals` with a second record per player (N7): each player holds the profile and
-- one save slot, both renewing at the period of the profile, since the lease is not written in the
-- record and every server must agree on it. A slot brings no budget of its own: the share of the
-- write budget is measured, not judged against the share stated for one record (E10), and the
-- run must still meet no throttle code and keep every record.
local scenario: ScenarioTypes.Scenario = {
    name = "fullServerSlotRenewals",
    summary = "A server holds the profile and one save slot of fifty players for an hour and nobody "
        .. "plays: every write is a renewal of one of two records per player, measured (N7, E10).",
    proves = { "N7", "E10", "E3" },
    needs = { "records" },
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
                        local records = library.records
                        if records ~= nil then
                            records.create(userId, "slot", "1")
                        end
                    end
                end)
            end
        end)
        -- The loads are over, and with them the burst of a server that fills at once.
        stage.sleep(60)
        history.record({ kind = "budgetStart", server = "A", amount = PLAYERS, detail = "measure" })
        stage.sleep(HOLD_SECONDS)
        history.record({ kind = "budgetEnd", server = "A", amount = #sessions })
        -- The release of a profile releases its slot first (N7).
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
