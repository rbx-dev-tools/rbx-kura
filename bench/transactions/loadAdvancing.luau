-- Loads a record on the memory world from a spec, moving the clocks while the load waits (for the
-- lease of a server that stopped, for a decision): the load runs on a thread of the server, and
-- the world advances a second at a time until it answers or `seconds` passed. Whether it loaded.
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

local function loadAdvancing(
    world: TestingTypes.MemoryWorld,
    services: ServiceTypes.Services,
    store: KuraTypes.Store,
    id: KuraTypes.Id,
    seconds: number
): boolean
    local answer: { result: KuraTypes.ResultOf<KuraTypes.Session, KuraTypes.LoadReason>? } = {}
    services.tasks.spawn(function()
        answer.result = store.loadAsync(id)
    end)
    local waited = 0
    while answer.result == nil and waited < seconds do
        world.advance(1)
        waited += 1
    end
    local result = answer.result
    return result ~= nil and result.ok
end

return loadAdvancing
