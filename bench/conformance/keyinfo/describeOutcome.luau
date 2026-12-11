-- One outcome of `tryWrite` as the words of a note: accepted, or refused with the first line of the
-- error, and whether anything was stored.
local KeyInfoTypes = require("./KeyInfoTypes")

local function describeOutcome(outcome: KeyInfoTypes.Outcome): string
    if outcome.accepted then
        return "accepted"
    end
    return `refused ({outcome.problem}), {if outcome.stored then "a value was stored" else "nothing stored"}`
end

return describeOutcome
