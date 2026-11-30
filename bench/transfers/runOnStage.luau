-- Runs the body of a spec as the director of a fresh world, with the stage of the transfer
-- scenarios, then stops every server so the world can end, also when the body threw: a server
-- left running saves for ever, and the world would never end. A failed expectation or a thread
-- that threw fails the caller. Returns the world, for what the keys hold afterwards.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTransferStage = require("./createTransferStage")
local runInWorld = require("../spec/runInWorld")
local tryCall = require("../../src/modules/inbox/tryCall")

local function runOnStage(
    seed: number,
    body: (stage: TransferTypes.Stage) -> (),
    limits: InboxTypes.Config?
): WorldTypes.World
    local problem: string? = nil
    local world = runInWorld(seed, function(made: WorldTypes.World)
        local stage = createTransferStage(made, limits)
        problem = tryCall(function()
            body(stage)
        end)
        for _, server in made.servers do
            server.crash()
        end
    end)
    if problem ~= nil then
        error(problem, 0)
    end
    return world
end

return runOnStage
