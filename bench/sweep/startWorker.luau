-- Starts one worker process of a sweep. Its error output is drained at all times, keeping its end
-- for the failure of a worker that dies: a worker blocked on a full error pipe would never answer.
local SweepTypes = require("./SweepTypes")
local process = require("@lune/process")
local task = require("@lune/task")

local function startWorker(program: string, arguments: { string }): SweepTypes.Worker
    local child = process.create(program, arguments)
    local worker: SweepTypes.Worker = { child = child, buffer = "", errors = "", errorsEnded = false }
    task.spawn(function()
        while true do
            local ok, chunk = pcall(function(): string?
                return child.stderr:read(65536)
            end)
            if not ok or chunk == nil or chunk == "" then
                break
            end
            worker.errors = string.sub(worker.errors .. chunk, -2000)
        end
        worker.errorsEnded = true
    end)
    return worker
end

return startWorker
