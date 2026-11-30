-- `crashTakeover`, a taker: load the record its holder left held and no longer renews. The load
-- may only return after the whole lease plus the takeover margin. Two servers play this part at
-- once: the first to take the record is then asked for it by the second, and hands it over; the
-- second keeps it, lets the former holder try its stale save, and saves once more.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "crashTakeover"
-- What a taker needs once the holder is cut off: the takeover, the hand-over, the stale save.
local NEEDS_SECONDS = 95

local function crashTaker(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.crashTakeover
    local met = stage.sync.await("crash.cut", stage.left() - NEEDS_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "crash.cut", met = met ~= nil })
    if met == nil then
        return
    end
    if stage.sync.peek("crash.first") ~= nil then
        -- The record was taken already: this task started too late to be one of the takers.
        stage.emit(SCENARIO, "late", {})
        return
    end
    local held = stage.load(SCENARIO, player)
    stage.snapshot(SCENARIO, "taken", player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.TAKER_COINS, stage.role)

    local first = stage.sync.peek("crash.first")
    if first == nil then
        stage.sync.mark("crash.first", stage.role)
        stage.emit(SCENARIO, "first", {})
        if stage.awaitSignal("released", player, CoreRunFormat.FIRST_HOLD_SECONDS, nil) then
            stage.emit(SCENARIO, "handedOver", {})
            return
        end
        -- Nobody asked for the record: this server is the only taker of the run.
    end

    stage.save(SCENARIO, player)
    stage.emit(SCENARIO, "final", { alone = first == nil })
    stage.sync.mark("crash.final", stage.role)
    local tried = stage.sync.await("crash.staleTried", CoreRunFormat.STEP_WAIT_SECONDS)
    local outcome = stage.playerData.saveAsync(player)
    local data = stage.read(player)
    stage.emit(SCENARIO, "finalSave", {
        outcome = outcome,
        staleTried = tried ~= nil,
        coins = if data then data.coins else nil,
        visits = if data then data.visits else nil,
    })
    stage.snapshot(SCENARIO, "end", player)
    stage.release(SCENARIO, held)
end

return crashTaker
