-- Runs what the Luau execution task runs, on the simulated engine, with a simulated writer playing
-- the runner's outside writes when `withOutside` is set. Returns the lines the task printed and the
-- writes that were made.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")
local RealFormat = require("../conformance/real/RealFormat")
local RealTypes = require("../conformance/real/RealTypes")
local createSimEngine = require("./createSimEngine")
local runInWorld = require("../spec/runInWorld")
local runOnServer = require("../conformance/real/runOnServer")
local storeName = require("../conformance/real/storeName")

local WRITER = "outside"

local function simulateTask(
    options: RealTypes.Options,
    encode: (value: unknown) -> string,
    withOutside: boolean
): ({ string }, CloudTypes.OutsideStats)
    local lines: { string } = {}
    local stats: CloudTypes.OutsideStats = { sent = 0, failed = 0 }

    runInWorld(1, function(world)
        -- Every cached value lives its full 4 seconds, so the cache measurements meet a stale read.
        world.cache.lifetime.min = world.cache.lifetime.max
        local writer = world.addServer(WRITER)
        local store = writer.getDataStore(storeName(options.runId, RealFormat.PURPOSE_PROBES))
        writer.spawn(function()
            for round = 1, if withOutside then CloudFormat.OUTSIDE_ROUNDS else 0 do
                for _, key in { RealFormat.OUTSIDE_CACHE_KEY, RealFormat.OUTSIDE_CONTENDED_KEY } do
                    local ok = pcall(function()
                        store:SetAsync(key, { n = round })
                    end)
                    stats.sent += 1
                    stats.failed += if ok then 0 else 1
                end
                writer.sleep(CloudFormat.OUTSIDE_ROUND_SECONDS)
            end
        end)

        runOnServer(
            createSimEngine(world, encode, function(line: string)
                table.insert(lines, line)
            end),
            options
        )
    end)
    return lines, stats
end

return simulateTask
