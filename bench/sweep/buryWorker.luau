-- Waits, at most `SweepFormat.BURY_SECONDS`, for a worker of a sweep that ended to exit and for
-- its error output to be read to the end, so the failure of a worker that died carries all it
-- wrote. Returns its exit code, or nil when it did not come in time.
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")
local task = require("@lune/task")

local function buryWorker(worker: SweepTypes.Worker): number?
    local code: number? = nil
    local exited = false
    task.spawn(function()
        local ok, status = pcall(function()
            return worker.child:status()
        end)
        code = if ok then status.code else nil
        exited = true
    end)
    local deadline = os.clock() + SweepFormat.BURY_SECONDS
    while not (exited and worker.errorsEnded) and os.clock() < deadline do
        task.wait(0.01)
    end
    return code
end

return buryWorker
