-- `unlocked`, the reader (requirement C3): once the other server saved the record and still keeps
-- it loaded, load it here too. With no owner in the key, the load waits for no lease and no
-- release, and finds what the writer saved.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "unlocked"

local function unlockedReader(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.unlocked
    local met = stage.sync.await("unlocked.saved", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "unlocked.saved", met = met ~= nil })
    if met == nil then
        return
    end
    local unlocked = stage.unlocked
    local started = stage.elapsed()
    local loaded = unlocked.loadAsync(player)
    local fields: CoreRunTypes.Fields = { ok = loaded.ok, seconds = stage.elapsed() - started }
    if loaded.ok then
        local settings = unlocked.read(player, stage.settings)
        fields.volume = if settings ~= nil then settings.volume else nil
        fields.by = if settings ~= nil then settings.by else nil
    end
    stage.emit(SCENARIO, "read", fields)
    stage.sync.mark("unlocked.read")
    if loaded.ok then
        stage.emit(SCENARIO, "release", { outcome = unlocked.releaseAsync(loaded.value) })
    end
end

return unlockedReader
