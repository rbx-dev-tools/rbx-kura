-- Ends a match on a union of literal strings, or on the tag of a tagged union: called after the
-- last case with the value (or its tag), whose type is `never` once every case was handled, so a
-- case added to the union and not to the match is an error of the analysis under both solvers.
-- Reached at run time only by a value outside its declared type, which is a defect: it raises.
--
--   if outcome == "Saved" then ... elseif outcome == "Failed" then ... end
--   return exhaustiveMatch(outcome)
local function exhaustiveMatch(value: never): never
    error(`no case for the value {tostring(value)}`, 2)
end

return exhaustiveMatch
