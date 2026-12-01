-- Reads one answer line of a worker (`runWorker`): an outcome or a failure, after its prefix.
-- Throws on a line that is neither, or that its decoder refuses.
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")
local decodeFailure = require("./decodeFailure")
local decodeOutcome = require("./decodeOutcome")

local function decodeAnswer(line: string): SweepTypes.WorkerAnswer
    local outcomePrefix, failedPrefix = SweepFormat.OUTCOME_PREFIX, SweepFormat.FAILED_PREFIX
    if string.sub(line, 1, #outcomePrefix) == outcomePrefix then
        return { kind = "outcome", outcome = decodeOutcome(string.sub(line, #outcomePrefix + 1)) }
    elseif string.sub(line, 1, #failedPrefix) == failedPrefix then
        return { kind = "failed", failure = decodeFailure(string.sub(line, #failedPrefix + 1)) }
    end
    error("an answer with no prefix", 0)
end

return decodeAnswer
