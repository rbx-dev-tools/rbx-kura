-- Runs `run` in a thread of the golden server and moves the world's clock one second at a time
-- until it returns, at most `GoldenFormat.WAIT_SECONDS`: what a call that yields needs on a memory
-- world. True when it returned.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

local function awaitGolden(world: TestingTypes.MemoryWorld, golden: GoldenTypes.Golden, run: () -> ()): boolean
    local done = false
    golden.services.tasks.spawn(function()
        run()
        done = true
    end)
    local waited = 0
    while not done and waited < GoldenFormat.WAIT_SECONDS do
        world.advance(1)
        waited += 1
    end
    return done
end

return awaitGolden
