-- The report of a run as Markdown: the cases against the fake, the measurements with what the fake
-- does today, the error texts the service raised, and what became of the run's stores.
local CloudTypes = require("./CloudTypes")
local serde = require("@lune/serde")

-- A table cell cannot hold a pipe or a line break.
local function cell(text: string): string
    return (string.gsub(string.gsub(text, "|", "\\|"), "%s*\n%s*", " "))
end

local function formatReport(report: CloudTypes.Report): string
    local out: { string } = {}
    local function line(text: string)
        table.insert(out, text)
    end

    local counts: { [string]: number } = {}
    for _, row in report.rows do
        counts[row.verdict] = (counts[row.verdict] or 0) + 1
    end
    local summary: { string } = {}
    for _, verdict in { "pass", "divergence", "fail", "missing", "skipped" } do
        if counts[verdict] then
            table.insert(summary, `{counts[verdict]} {verdict}`)
        end
    end

    line("# Data store conformance on the real service")
    line("")
    if report.simulated then
        line("**Simulated run: the task ran on the fake, in Lune. Nothing below comes from Roblox.**")
        line("")
    end
    line(
        `Run \`{report.runId}\`: **{if report.ok then "passed" else "FAILED"}**. Cases: {table.concat(summary, ", ")}.`
    )
    line(
        `The task ended {report.taskState} after {string.format("%.0f", report.taskSeconds)} s`
            .. (if report.taskError then `: {cell(report.taskError)}` else ".")
    )
    line("")
    line("## Cases")
    line("")
    line("| Case | Verdict | Seconds | Details |")
    line("|---|---|---|---|")
    for _, row in report.rows do
        line(`| {cell(row.name)} | {row.verdict} | {string.format("%.1f", row.seconds)} | {cell(row.detail)} |`)
    end
    line("")
    line("## Measurements")
    line("")
    line("| Measurement | Question | Status | On the real service | The fake today |")
    line("|---|---|---|---|---|")
    for _, measure in report.measures do
        line(
            `| {measure.name} | {measure.question} | {measure.status} | {cell(measure.reading)} | {cell(measure.fake)} |`
        )
    end
    for _, measure in report.measures do
        if next(measure.fields) ~= nil then
            line("")
            line(`\`{measure.name}\`: \`{cell(serde.encode("json", measure.fields))}\``)
        end
    end
    line("")
    line("## Notes of the cases")
    line("")
    if #report.notes == 0 then
        line("None.")
    end
    for _, note in report.notes do
        line(`- \`{note.case}\`: {cell(note.text)}`)
    end
    line("")
    line("## Error texts the service raised during the cases")
    line("")
    if #report.errors == 0 then
        line("None.")
    end
    for _, seen in report.errors do
        line(`- {seen.op}: \`{cell(seen.message)}\``)
    end
    line("")
    line("## The run")
    line("")
    line(`- Writes from outside the server: {report.outside.sent} sent, {report.outside.failed} refused.`)
    if report.outside.firstProblem then
        line("  The first write that raised:")
        line("")
        line("  ```text")
        for _, part in string.split(report.outside.firstProblem, "\n") do
            line(`  {part}`)
        end
        line("  ```")
        line("")
    end
    line(`- Stores deleted: {#report.cleanup.deleted}. Stores left behind: {#report.cleanup.failed}.`)
    for _, name in report.cleanup.failed do
        line(`  - \`{name}\` could not be deleted`)
    end
    if #report.cleanup.deleted == 0 and #report.cleanup.failed == 0 and not report.simulated then
        line("  - No store of the run was found. If the task ran, its stores are still there: delete them by hand.")
    end
    if report.unreadable > 0 then
        line(`- {report.unreadable} record line(s) of the task could not be read.`)
    end
    line("")
    return table.concat(out, "\n")
end

return formatReport
