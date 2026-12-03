-- Runs what the tasks of the core suite run, on simulated servers: one server per role over the
-- fake data stores, in the waves the runner starts (`planWaves`), the servers of a wave a few
-- seconds apart as queued tasks are, with the same role scripts and the same wire as on a Roblox
-- server. Returns the lines each role printed.
--
-- A task that ends does not stop its server here: the core goes on renewing what it holds. So
-- every server is crashed once the roles of every wave are done, or when the time is up, or when
-- something threw: a server left running would save for ever and the world would never end.
local CloudFormat = require("./CloudFormat")
local CoreRunFormat = require("../realcore/CoreRunFormat")
local CoreRunTypes = require("../realcore/CoreRunTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createBenchServices = require("../adapters/createBenchServices")
local planWaves = require("./planWaves")
local runInWorld = require("../spec/runInWorld")
local runRole = require("../realcore/runRole")

-- The longest a role may be late, and the virtual seconds after which a wave is given up.
local SKEW_SECONDS = 20
local LIMIT_SECONDS = 600

local function simulateCoreTasks(
    seed: number,
    runId: string,
    roles: { string },
    encode: (value: unknown) -> string,
    -- Seconds a role starts late, on top of what the seed draws: a task that stayed queued.
    late: { [string]: number }?
): { [string]: { string } }
    local lines: { [string]: { string } } = {}
    local problem: string? = nil
    local lateBy: { [string]: number } = late or {}

    runInWorld(seed, function(world: WorldTypes.World)
        local scheduler = world.scheduler
        local finished = 0
        local ok, raised = pcall(function()
            local started = 0
            for _, wave in planWaves(roles, CoreRunFormat.BARRIER, CloudFormat.TASKS_AT_ONCE) do
                local givenUpAt = scheduler.now() + LIMIT_SECONDS
                for _, role in wave do
                    local printed: { string } = {}
                    lines[role] = printed
                    local server = world.addServer(role)
                    local skew = world.scenarioRandom.range(0, SKEW_SECONDS) + (lateBy[role] or 0)
                    local engine: CoreRunTypes.Engine = {
                        services = createBenchServices(server),
                        nowMs = function(): number
                            return math.floor((SimFormat.EPOCH_SECONDS + scheduler.now()) * 1000)
                        end,
                        encode = encode,
                        print = function(line: string)
                            table.insert(printed, line)
                        end,
                        budget = function(requestType: string): number
                            return math.floor(server.budget.available(requestType))
                        end,
                    }
                    started += 1
                    server.spawn(function()
                        server.sleep(skew)
                        runRole(engine, { runId = runId, role = role })
                        finished += 1
                    end)
                end
                while finished < started and scheduler.now() < givenUpAt do
                    world.sleep(1)
                end
            end
        end)
        if not ok then
            problem = tostring(raised)
        end
        for _, server in world.servers do
            server.crash()
        end
    end)
    if problem ~= nil then
        error(problem, 0)
    end
    return lines
end

return simulateCoreTasks
