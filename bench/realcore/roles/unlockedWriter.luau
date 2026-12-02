-- `unlocked`, the writer (requirement C3): load a record of the `unlocked` instance, change its
-- settings, save, and keep it loaded while the other server loads the same record: no owner and no
-- lease, so that load waits for nothing. Then release.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "unlocked"

local function unlockedWriter(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.unlocked
    local unlocked = stage.unlocked
    local started = stage.elapsed()
    local loaded = unlocked.loadAsync(player)
    stage.emit(SCENARIO, "load", { ok = loaded.ok, seconds = stage.elapsed() - started })
    if not loaded.ok then
        return
    end
    local changed = stage.settings.update(player, function(_: CoreRunTypes.Settings): CoreRunTypes.Settings?
        return { volume = CoreRunFormat.UNLOCKED_VOLUME, by = stage.role }
    end)
    local outcome = unlocked.saveAsync(player)
    stage.emit(SCENARIO, "save", { changed = changed.ok, outcome = outcome })
    stage.snapshot(SCENARIO, "saved", player)
    stage.sync.mark("unlocked.saved")
    local read = stage.sync.await("unlocked.read", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "unlocked.read", met = read ~= nil })
    stage.emit(SCENARIO, "release", { outcome = unlocked.releaseAsync(loaded.value) })
end

return unlockedWriter
