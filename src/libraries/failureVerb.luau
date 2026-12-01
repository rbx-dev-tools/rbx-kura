-- How a call of game code failed, as the verb a report uses: "raised" or "yielded" (requirement
-- A12). The one place that matches on `LibraryTypes.FailureKind`, so a new kind of failure is an
-- error of the analysis here rather than a report that calls it "raised".
local LibraryTypes = require("./LibraryTypes")
local exhaustiveMatch = require("./exhaustiveMatch")

local function failureVerb(kind: LibraryTypes.FailureKind): "raised" | "yielded"
    if kind == "Raised" then
        return "raised"
    elseif kind == "Yielded" then
        return "yielded"
    end
    return exhaustiveMatch(kind)
end

return failureVerb
