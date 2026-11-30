-- The workers a sweep starts when `--jobs` is not given: one per core of the host, at most
-- `SweepFormat.MAX_JOBS`, and one, in the sweep's own process, when the count cannot be read.
local SweepFormat = require("./SweepFormat")
local process = require("@lune/process")

local ASK: { { string } } = { { "nproc" }, { "sysctl", "-n", "hw.ncpu" } }

local function defaultJobs(): number
    local cores = tonumber(process.env.NUMBER_OF_PROCESSORS)
    for _, command in ASK do
        if cores ~= nil then
            break
        end
        local ok, result = pcall(process.exec, command[1], { table.unpack(command, 2) }, nil)
        if ok and result.ok then
            cores = tonumber(string.match(result.stdout, "%d+"))
        end
    end
    return math.clamp(math.floor(cores or 1), 1, SweepFormat.MAX_JOBS)
end

return defaultJobs
