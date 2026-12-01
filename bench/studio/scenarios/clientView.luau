-- Two clients play while the server holds a secret in each profile. Each client then looks
-- through everything it can see (`client/scanClientView.luau`): it must find its coins, which the
-- game shows on purpose, and nothing of the secret or of the library.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local waitForPlayers = require("../waitForPlayers")

local function seed(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 2)
    if ids == nil then
        return { ok = false, detail = "two players were not loaded in time", facts = {} }
    end
    local game = stage.game
    local secret = StudioFormat.SECRET_PREFIX .. stage.runId
    for _, id in ids do
        local updated = game.playerData.update(
            id,
            game.profile,
            function(data: StudioTypes.Profile): StudioTypes.Profile?
                return { visits = data.visits, secret = `{secret}-{math.abs(id)}` }
            end
        )
        if not updated.ok then
            return { ok = false, detail = `the profile of {id} was refused`, facts = {} }
        end
    end
    -- One save, so the secret also went through the data store port before the clients look.
    local outcome = game.playerData.saveAsync(ids[1])
    return { ok = true, detail = "a secret is in every profile", facts = { saved = outcome } }
end

local scenario: StudioTypes.Scenario = {
    name = "clientView",
    proves = "A client sees the data the game chooses to show and nothing server-only: no profile field, no library module.",
    plan = {
        { kind = "start", clients = 2 },
        { kind = "configure" },
        { kind = "phase", phase = "seed", seconds = 60 },
        { kind = "client", client = "client-1" },
        { kind = "client", client = "client-2" },
        { kind = "stop" },
    },
    phases = { seed = seed },
}

return scenario
