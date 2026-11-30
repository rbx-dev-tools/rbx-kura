-- A run reduced to two digests: one of its whole history as `formatHistory` writes it, one of the
-- verdicts and measures `checkHistory` found on it (`reportText`). Two runs with the same digests
-- recorded the same events, values included, and were judged the same. It is what a change made
-- only to speed the bench up must keep, seed by seed: `lune run bench -- fingerprint` prints them,
-- and `fingerprintRun.spec.luau` holds the digests of a few seeds taken before any such change.
local InvariantTypes = require("../invariants/InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local formatHistory = require("../scenarios/formatHistory")
local reportText = require("./reportText")
local serde = require("@lune/serde")

-- Returns "<history digest> <report digest>", each the first 16 hexadecimal digits of a SHA-256.
local function fingerprintRun(result: ScenarioTypes.RunResult, report: InvariantTypes.Report): string
    local history = serde.hash("sha256", formatHistory(result))
    local verdicts = serde.hash("sha256", reportText(report))
    return `{string.sub(history, 1, 16)} {string.sub(verdicts, 1, 16)}`
end

return fingerprintRun
