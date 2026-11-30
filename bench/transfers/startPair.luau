-- Two players of a spec on the servers given (the second optional): 1001 on `a` with 100 coins
-- already saved, and 1002 on `b`.
local TransferTypes = require("./TransferTypes")

local function startPair(stage: TransferTypes.Stage, a: TransferTypes.Node, b: TransferTypes.Node?)
    stage.join(a, 1001)
    stage.joined(a, 1001, 30)
    if b ~= nil then
        stage.join(b, 1002)
        stage.joined(b, 1002, 30)
    end
    stage.mint(a, 1001, 100)
    stage.sleep(11)
end

return startPair
