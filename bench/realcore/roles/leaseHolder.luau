-- `leaseUnconfirmed`: the exits stay closed while the lease of this server is not confirmed.
--
-- First, an acquisition that lands and raises: the load tries again, finds the record its own and
-- adopts it, with no lease (design 7.3). The write that confirms it is held back for a few
-- seconds, and the exits are looked at all that time: they must be closed at every look, and open
-- once that write is saved. Then a save that fails closes them at once, and the next save that
-- lands opens them again.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local PlayerDataTypes = require("../../../src/PlayerDataTypes")

local SCENARIO = "leaseUnconfirmed"

local function leaseHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.leaseUnconfirmed
    local playerData = stage.playerData
    local name = playerData.nameOf(player)
    stage.wire.plan(name.store, name.key, {
        { kind = "landThenRaise", seconds = 0 },
        { kind = "hold", seconds = CoreRunFormat.HOLD_SECONDS },
    })

    local confirmed, watching = false, true
    local open, closed = 0, 0
    local stop = playerData.signals.saved.connect(
        function(id: PlayerDataTypes.Id, outcome: PlayerDataTypes.SaveOutcome, _: number)
            if id == player and outcome == "Saved" then
                confirmed = true
            end
        end
    )
    stage.engine.services.tasks.spawn(function()
        while watching and not confirmed do
            if playerData.exitsOpen(player) then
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
        exitsOpen = playerData.exitsOpen(player),
        raised = stage.wire.raised(name.store, name.key),
    })
    local saved = stage.awaitSignal("saved", player, CoreRunFormat.STEP_WAIT_SECONDS, "Saved")
    watching = false
    stop()
    stage.emit(SCENARIO, "confirmed", {
        saved = saved,
        exitsOpen = playerData.exitsOpen(player),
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
