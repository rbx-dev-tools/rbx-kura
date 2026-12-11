-- The report of one exploration: how many runs, the breaches with the choices that made each one,
-- the runs that threw, the draws some runs never reached, the injections that never fired, and,
-- when seeded runs are given, which explored cases those seeds met.
local ExploreTypes = require("./ExploreTypes")
local choiceText = require("./choiceText")

local function formatExplore(title: string, report: ExploreTypes.Report, seedCases: { ExploreTypes.SeedCase }?): string
    local lines: { string } = {}
    local runs = report.runs
    local extent = if report.complete then "every combination of the choices" else "stopped by the bound on runs"
    local bounded = if report.truncated then "; choices past the bound took their first value" else ""
    table.insert(lines, `{title}: {#runs} runs, {extent}{bounded}`)

    local deepest: ExploreTypes.Run? = nil
    local fired = false
    for _, run in runs do
        if deepest == nil or #run.choices > #deepest.choices then
            deepest = run
        end
        fired = fired or run.injections > 0
    end
    if deepest ~= nil then
        local widths: { string } = {}
        for _, choice in deepest.choices do
            table.insert(widths, string.format("%d", choice.width))
        end
        local shape = if #widths > 0 then table.concat(widths, " x ") else "none"
        table.insert(lines, `choices of the deepest run (widths): {shape}`)
    end

    local function section(heading: string, keep: (run: ExploreTypes.Run) -> string?)
        local found: { string } = {}
        for _, run in runs do
            local text = keep(run)
            if text ~= nil then
                table.insert(found, `  run {run.index} {choiceText(run.choices)}{text}`)
            end
        end
        table.insert(lines, `{heading}: {#found}`)
        table.move(found, 1, #found, #lines + 1, lines)
    end
    section("runs that breached", function(run: ExploreTypes.Run): string?
        return if #run.breaches > 0 then `: {table.concat(run.breaches, ", ")}` else nil
    end)
    section("runs that threw", function(run: ExploreTypes.Run): string?
        local failure = run.failure
        return if failure ~= nil then `: {string.split(failure, "\n")[1]}` else nil
    end)
    local depth = if deepest ~= nil then #deepest.choices else 0
    section("runs that made fewer choices than the deepest (a draw never reached)", function(run): string?
        return if #run.choices < depth then "" else nil
    end)
    if fired then
        section("runs where no injection fired (other runs had one)", function(run): string?
            return if run.injections == 0 and run.failure == nil then "" else nil
        end)
    end

    if seedCases ~= nil then
        local explored: { [string]: boolean } = {}
        for _, run in runs do
            explored[choiceText(run.choices)] = true
        end
        local met: { [string]: boolean } = {}
        local distinct, outside = 0, 0
        local breached: { string } = {}
        local silent: { string } = {}
        for _, case in seedCases do
            local key = choiceText(case.choices)
            if fired and case.injections == 0 and case.failure == nil then
                table.insert(silent, `seed {case.seed} {key}`)
            end
            if not explored[key] then
                outside += 1
            elseif not met[key] then
                met[key] = true
                distinct += 1
            end
            if #case.breaches > 0 or case.failure ~= nil then
                local what = if case.failure ~= nil then "threw" else table.concat(case.breaches, ", ")
                table.insert(breached, `  seed {case.seed} {key}: {what}`)
            end
        end
        table.insert(
            lines,
            `seeds 1 to {#seedCases}: met {distinct} of the {#runs} explored cases, `
                .. `{outside} seeds a case the exploration did not run`
        )
        local unmet: { string } = {}
        for _, run in runs do
            if not met[choiceText(run.choices)] then
                table.insert(unmet, choiceText(run.choices))
            end
        end
        table.insert(lines, `explored cases no seed met: {#unmet}`)
        if #unmet > 0 then
            table.insert(lines, `  {table.concat(unmet, " ")}`)
        end
        if fired then
            table.insert(lines, `seeds where no injection fired: {#silent}`)
            if #silent > 0 then
                table.insert(lines, `  {table.concat(silent, ", ")}`)
            end
        end
        table.insert(lines, `seeds that breached or threw: {#breached}`)
        table.move(breached, 1, #breached, #lines + 1, lines)
    end
    return table.concat(lines, "\n") .. "\n"
end

return formatExplore
