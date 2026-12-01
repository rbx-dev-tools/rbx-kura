-- `view`, the holder: load a record, add coins, save them, and keep the record while the other
-- server views it (requirement A17). Nothing more is added, so the value the holder last saved
-- is the one the view must show.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "view"

local function viewHolder(stage: CoreRunTypes.Stage)
    local player = CoreRunFormat.PLAYERS.view
    local held = stage.load(SCENARIO, player)
    if held == nil then
        return
    end
    stage.add(player, CoreRunFormat.VIEW_COINS, stage.role)
    stage.settle(SCENARIO, player)
    stage.sync.mark("view.held")
    local done = stage.sync.await("view.done", CoreRunFormat.STEP_WAIT_SECONDS)
    stage.emit(SCENARIO, "met", { mark = "view.done", met = done ~= nil })
    stage.release(SCENARIO, held)
end

return viewHolder
