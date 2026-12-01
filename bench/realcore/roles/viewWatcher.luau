-- `view`, the watcher: once the other server holds the record and saved it, view it twice
-- (requirement A17). The first view is one read of the key; the second is answered from what
-- this server kept. Then say what the key holds: the view wrote nothing to it.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "view"

local function viewWatcher(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.view
    local met = stage.sync.await("view.held", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "view.held", met = met ~= nil })
    if met == nil then
        return
    end
    for _, name in { "view", "viewAgain" } do
        local started = stage.elapsed()
        local viewed = stage.playerData.viewAsync(player)
        local fields: CoreRunTypes.Fields = { ok = viewed.ok, seconds = stage.elapsed() - started }
        if viewed.ok then
            local progress = viewed.value.read(stage.progress)
            fields.exists = viewed.value.exists
            fields.held = viewed.value.held
            fields.coins = if progress ~= nil then progress.coins else nil
            fields.visits = if progress ~= nil then table.concat(progress.visits, ",") else nil
        else
            fields.reason = viewed.reason
        end
        stage.emit(SCENARIO, name, fields)
    end
    stage.snapshot(SCENARIO, "viewed", player)
    stage.sync.mark("view.done")
end

return viewWatcher
