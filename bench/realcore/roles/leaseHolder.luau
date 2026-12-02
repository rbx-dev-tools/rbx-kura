-- `leaseUnconfirmed`: value cannot move while the lease of this server is not confirmed.
--
-- First, an acquisition that lands and raises: the load tries again, finds the record its own and
-- adopts it, with no lease (design 7.3). The write that confirms it is held back for a few
-- seconds, and `canMoveValue` is asked all that time: it must answer false at every look, and true
-- once that write is saved. Then a save that fails closes them at once, and the next save that
-- lands opens them again.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local KuraTypes = require("../../../src/KuraTypes")

local SCENARIO = "leaseUnconfirmed"

local function leaseHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.leaseUnconfirmed
    local store = stage.store
    local name = store.nameOf(player)
    stage.wire.plan(name.store, name.key, {
        { kind = "landThenRaise", seconds = 0 },
        { kind = "hold", seconds = CoreRunFormat.HOLD_SECONDS },
    })

    local confirmed, watching = false, true
    local open, closed = 0, 0
    local stop = store.signals.saved.connect(function(id: KuraTypes.Id, outcome: KuraTypes.SaveOutcome, _: number)
        if id == player and outcome == "Saved" then
            confirmed = true
        end
    end)
    stage.engine.services.tasks.spawn(function()
        while watching and not confirmed do
            if store.canMoveValue(player) then
                open += 1
            else
                closed += 1
            end
            stage.wait(CoreRunFormat.SAMPLE_SECONDS)
        end
    end)

    local held = stage.load(SCENARIO, player)
    if held == nil then
        watching = false
        stop()
        return
    end
    stage.emit(SCENARIO, "adopted", {
        canMoveValue = store.canMoveValue(player),
        raised = stage.wire.raised(name.store, name.key),
    })
    local saved = stage.awaitSignal("saved", player, CoreRunFormat.STEP_WAIT_SECONDS, "Saved")
    watching = false
    stop()
    stage.emit(SCENARIO, "confirmed", {
        saved = saved,
        canMoveValue = store.canMoveValue(player),
        looksOpen = open,
        looksClosed = closed,
    })

    stage.wire.cut(name.store, name.key, true)
    stage.save(SCENARIO, player)
    stage.wire.cut(name.store, name.key, false)
    stage.settle(SCENARIO, player)
    stage.snapshot(SCENARIO, "held", player)
    stage.release(SCENARIO, held)
end

return leaseHolder
