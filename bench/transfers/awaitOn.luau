-- Runs a call that yields on a thread of a server, as a game or a tool on that server makes it, and
-- waits for its answer from the director thread. Nil when the server stopped or the call did not
-- answer within `timeout` seconds.
local TransferTypes = require("./TransferTypes")

local function awaitOn<R>(stage: TransferTypes.Stage, node: TransferTypes.Node, timeout: number, call: () -> R): R?
    local answered = false
    local answer: R? = nil
    node.server.spawn(function()
        answer = call()
        answered = true
    end)
    local waited = 0
    while not answered and waited < timeout and node.server.status() == "running" do
        stage.sleep(0.25)
        waited += 0.25
    end
    return answer
end

return awaitOn
