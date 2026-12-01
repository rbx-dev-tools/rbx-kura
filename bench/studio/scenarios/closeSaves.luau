-- The playtest is stopped with three players in, their last changes not saved yet, and every write
-- slowed by `CLOSE_SLOW_SECONDS`. The library's BindToClose must release every record, with its
-- data, within the budget Roblox gives. The server is gone once the stop returns, so a
-- BindToClose of the harness watches the releases and sends its verdict to the runner's sink.
local StudioFormat = require("../StudioFormat")
local StudioTypes = require("../StudioTypes")
local encodeVerdict = require("../encodeVerdict")
local readStored = require("../readStored")
local waitForPlayers = require("../waitForPlayers")
local waitForReleases = require("../waitForReleases")

local function judgeClose(stage: StudioTypes.Stage, started: number): StudioTypes.Verdict
    local game = stage.game
    local ids = stage.memo.ids
    local released = waitForReleases(stage, ids, StudioFormat.CLOSE_SECONDS)
    local seconds = math.round((game.services.clocks.clock() - started) * 100) / 100
    local facts: { [string]: StudioTypes.Fact } = { seconds = seconds, players = #ids }
    if not released then
        return { ok = false, detail = "a record was not released before the end of the budget", facts = facts }
    end
    for _, id in ids do
        local stored = readStored(game, id)
        if stored.holder ~= nil or stored.balance ~= stage.memo.expected[id] then
            return {
                ok = false,
                detail = `the record of {id} holds {stored.balance} held by {stored.holder}`,
                facts = facts,
            }
        end
    end
    return { ok = true, detail = `every record released with its data in {seconds} s`, facts = facts }
end

local function change(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 3)
    if ids == nil then
        return { ok = false, detail = "three players were not loaded in time", facts = {} }
    end
    local game = stage.game
    game.slow.seconds = StudioFormat.CLOSE_SLOW_SECONDS
    for _, id in ids do
        local balance = StudioFormat.STUDIO_COINS + 10 * math.abs(id)
        local updated = game.playerData.update(id, game.coins, function(): StudioTypes.Coins?
            return { balance = balance }
        end)
        if not updated.ok then
            return { ok = false, detail = `the update of player {id} was refused`, facts = {} }
        end
        stage.memo.expected[id] = balance
    end
    stage.memo.ids = ids
    stage.engine.bindToClose(function()
        local verdict = judgeClose(stage, game.services.clocks.clock())
        stage.engine.report(
            `{StudioFormat.LOG_PREFIX} {stage.runId} closeSaves close {encodeVerdict(game.services, verdict)}`
        )
    end)
    return { ok = true, detail = `players {table.concat(ids, ", ")} changed, nothing saved yet`, facts = {} }
end

local scenario: StudioTypes.Scenario = {
    name = "closeSaves",
    proves = "Stopping a server with players in runs BindToClose, which saves and releases every record within its budget.",
    plan = {
        { kind = "start", clients = 3 },
        { kind = "configure" },
        { kind = "phase", phase = "change", seconds = 60 },
        { kind = "stop" },
        { kind = "sink", phase = "close" },
    },
    phases = { change = change },
}

return scenario
