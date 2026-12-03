-- `support`, the tools of requirements X2 and X5 on a real server: load a record, add coins and
-- save, then keep it while a second server asks a restore and an erasure (`supportTaker`), and
-- save again. Then, through this instance, ask a restore while it holds the record (refused
-- `Held`), release it, list the versions of its key (`ListVersionsAsync`), restore it to the
-- version current now (`GetVersionAtTimeAsync`, by a quiet load and a release), erase it
-- (`eraseAsync`: the mark, then the removal of the key), and ask a restore of the erased key
-- (refused `Erased`). A key keeps one version per UTC hour (section 0): the version current now
-- is the one this run just saved, so the restore must bring back the coins it saved.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local answerFields = require("./answerFields")

local SCENARIO = "support"

local function supportHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.support
    local store = stage.store
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.SUPPORT_COINS, stage.role)
    stage.settle(SCENARIO, player)

    stage.sync.mark("support.held")
    local asked = stage.sync.await("support.asked", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.sync.mark("support.closed")
    stage.emit(SCENARIO, "met", { mark = "support.asked", met = asked ~= nil })
    local outcome = stage.settle(SCENARIO, player)
    stage.emit(SCENARIO, "stillHeld", { ok = outcome == "Saved", reason = outcome })

    local started = stage.elapsed()
    stage.emit(SCENARIO, "restoreHeld", answerFields(store.restoreAsync(player, stage.engine.nowMs()), started, stage))
    stage.release(SCENARIO, held)

    started = stage.elapsed()
    local listed = store.listVersionsAsync(player)
    local fields = answerFields(listed, started, stage)
    fields.count = if listed.ok then #listed.value else nil
    stage.emit(SCENARIO, "listed", fields)

    started = stage.elapsed()
    stage.emit(SCENARIO, "restored", answerFields(store.restoreAsync(player, stage.engine.nowMs()), started, stage))
    stage.snapshot(SCENARIO, "restored", player)

    started = stage.elapsed()
    stage.emit(SCENARIO, "erased", answerFields(store.eraseAsync(player), started, stage))
    stage.snapshot(SCENARIO, "erased", player)

    started = stage.elapsed()
    stage.emit(
        SCENARIO,
        "restoreErased",
        answerFields(store.restoreAsync(player, stage.engine.nowMs()), started, stage)
    )
end

return supportHolder
