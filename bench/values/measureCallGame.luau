-- What one call of game code costs through each wrapper (requirement A12, design 20.3), in
-- microseconds per call: the function called directly, through `safeCall` (xpcall and a handler),
-- and through `callGame` with the yield check (a coroutine made for the call). The function is
-- trivial, so the figures are the wrappers' own.
local ValuesTypes = require("./ValuesTypes")
local callGame = require("../../src/libraries/callGame")
local safeCall = require("../../src/libraries/safeCall")

local CALLS = 100000

local function add(a: number, b: number): number
    return a + b
end

local function timeCalls(call: () -> ()): number
    local started = os.clock()
    for _ = 1, CALLS do
        call()
    end
    return (os.clock() - started) / CALLS * 1e6
end

local function measureCallGame(): { ValuesTypes.CallRow }
    return {
        {
            name = "direct",
            micros = timeCalls(function()
                add(1, 2)
            end),
        },
        {
            name = "safeCall",
            micros = timeCalls(function()
                safeCall(add, 1, 2)
            end),
        },
        {
            name = "callGame, yield check off",
            micros = timeCalls(function()
                callGame(false, add, 1, 2)
            end),
        },
        {
            name = "callGame, yield check on",
            micros = timeCalls(function()
                callGame(true, add, 1, 2)
            end),
        },
    }
end

return measureCallGame
