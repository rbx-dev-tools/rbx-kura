-- Crashes a server at its `step`-th committed write to the records of players and worlds (of every
-- instance), at once
-- or a moment later: the write has landed, what came after it has not. Over the seeds of a sweep a
-- random `step` puts the crash between every two writes of a story. Returns the stop of the watch.
local SimFormat = require("../sim/SimFormat")
local TradeTypes = require("./TradeTypes")
local isRecordStore = require("../transfers/isRecordStore")

local function crashAtWrite(stage: TradeTypes.Stage, node: TradeTypes.Node, step: number, lag: number): () -> ()
    local seen = 0
    return stage.watchWrites(node.name, function(_: number, store: string)
        if not isRecordStore(store) then
            return
        end
        seen += 1
        if seen ~= step or node.server.status() ~= "running" then
            return
        elseif lag <= 0 then
            node.server.crash()
        else
            stage.world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                stage.world.sleep(lag)
                if node.server.status() == "running" then
                    node.server.crash()
                end
            end)
        end
    end)
end

return crashAtWrite
