-- The report of a run of the core suite as Markdown: the verdict of each scenario with its
-- evidence, the measures, and what became of the tasks and of the stores.
local CloudTypes = require("./CloudTypes")

-- A table cell cannot hold a pipe or a line break.
local function cell(text: string): string
    return (string.gsub(string.gsub(text, "|", "\\|"), "%s*\n%s*", " "))
end

local function formatCoreReport(report: CloudTypes.CoreReport): string
    local out: { string } = {}
    local function line(text: string)
        table.insert(out, text)
    end

    local judgement = report.judgement
    local counts: { [string]: number } = {}
    for _, scenario in judgement.reports do
        counts[scenario.verdict] = (counts[scenario.verdict] or 0) + 1
    end
    local summary: { string } = {}
    for _, verdict in { "pass", "fail", "inconclusive" } do
        if counts[verdict] then
            table.insert(summary, `{counts[verdict]} {verdict}`)
        end
    end

    line("# The core on real servers")
    line("")
    if report.simulated then
        line("**Simulated run: the tasks ran on simulated servers, in Lune. Nothing below comes from Roblox.**")
        line("")
    end
    line(
        `Run \`{report.runId}\`: **{if report.ok then "passed" else "FAILED"}**. Scenarios: {table.concat(summary, ", ")}.`
    )
    line("")
    line("## Scenarios")
    line("")
    line("| Scenario | Verdict | Evidence |")
    line("|---|---|---|")
    for _, scenario in judgement.reports do
        local evidence: { string } = {}
        for _, text in scenario.failures do
            table.insert(evidence, text)
        end
        for _, text in scenario.doubts do
            table.insert(evidence, `undecided: {text}`)
        end
        for _, text in scenario.notes do
            table.insert(evidence, `note: {text}`)
        end
        local shown = if #evidence > 0 then cell(table.concat(evidence, "; ")) else "-"
        line(`| {scenario.scenario} | {scenario.verdict} | {shown} |`)
    end
    line("")
    line("## Measures")
    line("")
    line("| Scenario | Measure | Value |")
    line("|---|---|---|")
    for _, scenario in judgement.reports do
        local names: { string } = {}
        for name in scenario.measures do
            table.insert(names, name)
        end
        table.sort(names)
        for _, name in names do
            local value = scenario.measures[name]
            local shown = if value % 1 == 0 then string.format("%d", value) else string.format("%.3f", value)
            line(`| {scenario.scenario} | {name} | {shown} |`)
        end
    end
    line("")
    line("## The run")
    line("")
    for _, task in report.tasks do
        local reached = if table.find(judgement.done, task.role) ~= nil
            then "reached its end"
            else "did not reach its end"
        line(
            `- Task {task.role}: {task.state} after {string.format("%.0f", task.seconds)} s, {reached}`
                .. (if task.error then `: {cell(task.error)}` else ".")
        )
    end
    for _, server in judgement.servers do
        line(`- {cell(server)}.`)
    end
    line(`- The record a task left held when it ended: {judgement.taskEnd}.`)
    if #judgement.defects == 0 then
        line("- Defects the library reported: none.")
    end
    for _, defect in judgement.defects do
        line(`- Defect the library reported, {cell(defect)}`)
    end
    line(`- Events read: {judgement.events}. Lines that could not be read: {report.unreadable}.`)
    line(`- Stores deleted: {#report.cleanup.deleted}. Stores left behind: {#report.cleanup.failed}.`)
    for _, name in report.cleanup.failed do
        line(`  - \`{name}\` could not be deleted`)
    end
    if #report.cleanup.deleted == 0 and #report.cleanup.failed == 0 and not report.simulated then
        line("  - No store of the run was found. If the tasks ran, its stores are still there: delete them by hand.")
    end
    line("")
    return table.concat(out, "\n")
end

return formatCoreReport
