-- The thread form of `task.spawn` for a spec with no engine: resumes the thread at once, and what
-- it raises fails the spec.
local resumeThread = require("../../src/libraries/resumeThread")

local function resumeNow(waiter: thread, arrived: boolean)
    resumeThread(waiter, arrived, function(message: string)
        error(message, 0)
    end)
end

return resumeNow
