-- A run reduced to two digests: one of its whole history as `formatHistory` writes it, one of the
-- verdicts and measures `checkHistory` found on it. Two runs with the same digests recorded the
-- same events, values included, and were judged the same. It is what a change made only to speed
-- the bench up must keep, seed by seed: `lune run bench -- fingerprint` prints them, and
-- `fingerprintRun.spec.luau` holds the digests of a few seeds taken before any such change.
local InvariantTypes = require("../invariants/InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local formatHistory = require("../scenarios/formatHistory")
local serde = require("@lune/serde")

local function exact(value: number): string
    return string.format("%.17g", value)
end

-- The report as text: every violation in the order the checker sorted them, then every measure.
local function reportText(report: InvariantTypes.Report): string
    local lines: { string } = {}
    for _, violation in report.violations do
        table.insert(
            lines,
            table.concat({
                violation.id,
                violation.rule,
                exact(violation.t),
                violation.server or "-",
                if violation.user then exact(violation.user) else "-",
                violation.detail,
            }, "|")
        )
    end
    local metrics = report.metrics
    local windows: { string } = {}
    for _, window in metrics.staleWindows do
        table.insert(windows, exact(window))
    end
    table.insert(lines, `staleWindows {table.concat(windows, ",")}`)
    local measures: { { name: string, value: number } } = {
        { name = "maxStaleSeconds", value = metrics.maxStaleSeconds },
        { name = "dataLostSeconds", value = metrics.dataLostSeconds },
        { name = "dataLostActions", value = metrics.dataLostActions },
        { name = "itemsLost", value = metrics.itemsLost },
        { name = "coinsDuplicated", value = metrics.coinsDuplicated },
        { name = "coinsDestroyed", value = metrics.coinsDestroyed },
        { name = "coinsInTransit", value = metrics.coinsInTransit },
        { name = "loads", value = metrics.loads },
        { name = "loadFailures", value = metrics.loadFailures },
        { name = "maxLoadSeconds", value = metrics.maxLoadSeconds },
        { name = "kicks", value = metrics.kicks },
        { name = "maxShutdownSeconds", value = metrics.maxShutdownSeconds },
        { name = "shutdownsKilled", value = metrics.shutdownsKilled },
        { name = "erroredWrites", value = metrics.erroredWrites },
        { name = "erroredWritesRecognised", value = metrics.erroredWritesRecognised },
        { name = "releasesMisreported", value = metrics.releasesMisreported },
        { name = "releases", value = metrics.releases },
        { name = "threadErrors", value = metrics.threadErrors },
    }
    for _, measure in measures do
        table.insert(lines, `{measure.name} {exact(measure.value)}`)
    end
    table.insert(lines, `recognisesOwnWrite {tostring(metrics.recognisesOwnWrite)}`)
    return table.concat(lines, "\n")
end

-- Returns "<history digest> <report digest>", each the first 16 hexadecimal digits of a SHA-256.
local function fingerprintRun(result: ScenarioTypes.RunResult, report: InvariantTypes.Report): string
    local history = serde.hash("sha256", formatHistory(result))
    local verdicts = serde.hash("sha256", reportText(report))
    return `{string.sub(history, 1, 16)} {string.sub(verdicts, 1, 16)}`
end

return fingerprintRun
