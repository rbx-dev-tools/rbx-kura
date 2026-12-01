-- Kills a worker of a sweep and forgets it, without waiting for anything of it: a launcher in
-- front of Lune may keep its output open after the kill.
local SweepTypes = require("./SweepTypes")

local function abandonWorker(worker: SweepTypes.Worker)
    pcall(function()
        worker.child:kill()
    end)
end

return abandonWorker
