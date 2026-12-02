-- `support`, the tools of requirements X2 and X5 on a real server: load a record, add coins and
-- save, then, through the same instance, ask a restore while this server holds the record
-- (refused `Held`), release it, list the versions of its key (`ListVersionsAsync`), restore it to
-- the version current now (`GetVersionAtTimeAsync`, by a quiet load and a release), erase it
-- (`eraseAsync`: the mark, then the removal of the key), and ask a restore of the erased key
-- (refused `Erased`). A key keeps one version per UTC hour (section 0): the version current now
-- is the one this run just saved, so the restore must bring back the coins it saved.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local PlayerDataTypes = require("../../../src/PlayerDataTypes")

local SCENARIO = "support"

local function fieldsOf<R>(
    result: PlayerDataTypes.Result<R>,
    started: number,
    stage: CoreRunTypes.Stage
): CoreRunTypes.Fields
    return {
        ok = result.ok,
        reason = if result.ok then nil else result.reason,
        detail = if result.ok or result.detail == nil then nil else tostring(result.detail),
        seconds = stage.elapsed() - started,
    }
end

local function supportHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.support
    local playerData = stage.playerData
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.SUPPORT_COINS, stage.role)
    stage.settle(SCENARIO, player)

    local started = stage.elapsed()
    stage.emit(SCENARIO, "restoreHeld", fieldsOf(playerData.restoreAsync(player, stage.engine.nowMs()), started, stage))
    stage.release(SCENARIO, held)

    started = stage.elapsed()
    local listed = playerData.listVersionsAsync(player)
    local fields = fieldsOf(listed, started, stage)
    fields.count = if listed.ok then #listed.value else nil
    stage.emit(SCENARIO, "listed", fields)

    started = stage.elapsed()
    stage.emit(SCENARIO, "restored", fieldsOf(playerData.restoreAsync(player, stage.engine.nowMs()), started, stage))
    stage.snapshot(SCENARIO, "restored", player)

    started = stage.elapsed()
    stage.emit(SCENARIO, "erased", fieldsOf(playerData.eraseAsync(player), started, stage))
    stage.snapshot(SCENARIO, "erased", player)

    started = stage.elapsed()
    stage.emit(
        SCENARIO,
        "restoreErased",
        fieldsOf(playerData.restoreAsync(player, stage.engine.nowMs()), started, stage)
    )
end

return supportHolder
