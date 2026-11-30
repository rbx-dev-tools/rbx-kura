-- The next line a worker wrote that starts with one of the answer prefixes, or nil once its
-- output has ended. Any other line (a `print` of a library) is skipped. It blocks until a line or
-- the end comes: a worker killed through a launcher in front of Lune may never close its output,
-- so the sweep never waits on it for a killed worker (`sweepInParallel`).
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")

local function readAnswer(worker: SweepTypes.Worker): string?
    while true do
        local cut = string.find(worker.buffer, "\n", 1, true)
        if cut ~= nil then
            local line = string.gsub(string.sub(worker.buffer, 1, cut - 1), "\r$", "")
            worker.buffer = string.sub(worker.buffer, cut + 1)
            if
                string.sub(line, 1, #SweepFormat.OUTCOME_PREFIX) == SweepFormat.OUTCOME_PREFIX
                or string.sub(line, 1, #SweepFormat.FAILED_PREFIX) == SweepFormat.FAILED_PREFIX
            then
                return line
            end
        else
            local chunk = worker.child.stdout:read(65536)
            if chunk == nil or chunk == "" then
                return nil
            end
            worker.buffer ..= chunk
        end
    end
end

return readAnswer
