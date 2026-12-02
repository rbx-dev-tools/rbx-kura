-- Runs the read-back property (requirement A2, `bench/readback/runReadBack`) over more seeds than
-- the spec does: `lune run readback -- [runs] [first seed]`, by default
-- `ReadBackFormat.SWEEP_RUNS` seeds from 1. Prints every breach with the seed that replays it, and
-- exits with 1 when there is one.
local ReadBackFormat = require("../bench/readback/ReadBackFormat")
local describeBreach = require("../bench/readback/describeBreach")
local process = require("@lune/process")
local runReadBack = require("../bench/readback/runReadBack")

local runs = tonumber(process.args[1]) or ReadBackFormat.SWEEP_RUNS
local first = tonumber(process.args[2]) or 1
local breaches = 0
local started = os.clock()
for seed = first, first + runs - 1 do
    local breach = runReadBack(seed)
    if breach ~= nil then
        breaches += 1
        print(describeBreach(breach))
    end
    if (seed - first + 1) % 500 == 0 then
        print(`{seed - first + 1} of {runs} seeds, {breaches} breaches`)
    end
end
print(`read-back: {breaches} breaches in {runs} seeds from {first}, {math.floor(os.clock() - started)} s`)
process.exit(if breaches == 0 then 0 else 1)
