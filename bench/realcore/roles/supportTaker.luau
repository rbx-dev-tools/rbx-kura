-- `support`, the second server: while the first holds its record, ask a restore and an erasure of
-- it, as a support task would. Both must be refused (`Held`). It asks nothing once the first
-- stopped waiting: an erasure would then take a free record and change what the first does next.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local answerFields = require("./answerFields")

local SCENARIO = "support"

local function supportTaker(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.support
    local met = stage.sync.await("support.held", CoreRunFormat.STEP_WAIT_SECONDS)
    local open = met ~= nil and stage.sync.peek("support.closed") == nil
    stage.emit(SCENARIO, "met", { mark = "support.held", met = open })
    if not open then
        return
    end
    local started = stage.elapsed()
    stage.emit(
        SCENARIO,
        "takerRestore",
        answerFields(stage.store.restoreAsync(player, stage.engine.nowMs()), started, stage)
    )
    started = stage.elapsed()
    stage.emit(SCENARIO, "takerErase", answerFields(stage.store.eraseAsync(player), started, stage))
    stage.sync.mark("support.asked")
end

return supportTaker
