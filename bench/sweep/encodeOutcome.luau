-- The outcome of one seed as one line of JSON, for a worker to hand to the sweep that started it.
-- Every number is written as its exact text (`withExactNumbers`), which reads back as the same
-- number, -0, infinities and NaN included, so the summary the sweep folds is the one a single
-- process would have folded. `decodeOutcome` reads it back.
local SweepTypes = require("./SweepTypes")
local serde = require("@lune/serde")
local withExactNumbers = require("../libraries/withExactNumbers")

local function encodeOutcome(outcome: SweepTypes.SeedOutcome): string
    return serde.encode("json", withExactNumbers(outcome))
end

return encodeOutcome
