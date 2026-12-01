-- `crashTakeover`, the holder: load a record, save it, then be cut off from the data stores
-- without a release. For the service this server has crashed; here its threads live on, which
-- lets the run check both fences: value must stop moving on it by itself before anyone takes the
-- record, and once the wire is back its save must be refused and its stale data never written.
--
-- The task could not simply end instead: nothing says a server stops with its task, and its
-- shutdown may release what it holds (the `taskEnd` measurement looks at that).
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "crashTakeover"
-- Kept of the time of the task for what follows the wait.
local RESERVE_SECONDS = 20

local function crashHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.crashTakeover
    local name = stage.playerData.nameOf(player)
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.CRASH_COINS, stage.role)
    stage.settle(SCENARIO, player)
    stage.snapshot(SCENARIO, "held", player)

    stage.wire.cut(name.store, name.key, true)
    stage.emit(SCENARIO, "cut", { canMoveValue = stage.playerData.canMoveValue(player) })
    stage.sync.mark("crash.cut")
    -- What this server goes on believing: it must never reach the key.
    stage.add(player, CoreRunFormat.STALE_COINS, "stale")

    local wait = math.min(CoreRunFormat.CRASH_WAIT_SECONDS, stage.left() - RESERVE_SECONDS)
    local final = stage.sync.await("crash.final", wait)
    stage.emit(SCENARIO, "met", { mark = "crash.final", met = final ~= nil, by = final })

    stage.wire.cut(name.store, name.key, false)
    stage.save(SCENARIO, player)
    stage.emit(SCENARIO, "afterStale", { held = stage.read(player) ~= nil })
    stage.snapshot(SCENARIO, "afterStale", player)
    stage.sync.mark("crash.staleTried")
end

return crashHolder
