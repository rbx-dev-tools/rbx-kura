-- What the report says about the runs themselves: the runtime, the slices built, how each task
-- ended, and whether `--!native` took effect on the engine (the probe loop, plain over native).
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local summarize = require("../measure/summarize")

local function describe(label: string, results: ImmutTypes.Results): { string }
    local lines: { string } = {}
    local metas: { string } = {}
    local listed: { [string]: boolean } = {}
    for _, meta in results.metas do
        local text = `{meta.luau}, {meta.rounds} rounds, inventory of {meta.items} items and {meta.tables} tables`
        if not listed[text] then
            listed[text] = true
            table.insert(metas, text)
        end
    end
    table.insert(lines, `- {label}: {if #metas > 0 then table.concat(metas, "; ") else "no record"}.`)
    for _, ending in results.ends do
        local stopped = if ending.stopped then `, stopped: {ending.stopped}` else ", every measure taken"
        table.insert(lines, `  - task {ending.task}: {string.format("%.0f", ending.seconds)} s of measures{stopped}`)
    end
    if results.unreadable > 0 then
        table.insert(lines, `  - {results.unreadable} unreadable records`)
    end
    return lines
end

local function formatRun(
    file: ImmutTypes.ResultsFile?,
    engine: ImmutTypes.Results?,
    lune: ImmutTypes.Results?
): { string }
    local lines: { string } = {}
    if lune ~= nil then
        local described = describe("Lune", lune)
        table.move(described, 1, #described, #lines + 1, lines)
    end
    if file ~= nil and engine ~= nil then
        local kind = if file.simulated then "simulated in Lune, nothing from Roblox" else "Roblox servers"
        local states: { string } = {}
        for index, run in file.tasks do
            local problem = if run.error then ` ({run.error})` else ""
            table.insert(states, `task {index} {run.state} in {string.format("%.0f", run.seconds)} s{problem}`)
        end
        local described = describe(`Engine ({kind})`, engine)
        table.move(described, 1, #described, #lines + 1, lines)
        table.insert(lines, `  - {table.concat(states, "; ")}`)

        local spins: { [string]: { number } } = {}
        for _, probe in engine.probes do
            spins[probe.variant] = spins[probe.variant] or {}
            table.move(probe.seconds, 1, #probe.seconds, #spins[probe.variant] + 1, spins[probe.variant])
        end
        local plain, native = spins.plain, spins.native
        if plain ~= nil and native ~= nil then
            local ratio = summarize(plain).median / math.max(summarize(native).median, 1e-9)
            local verdict = if ratio >= ImmutFormat.NATIVE_RATIO
                then "native code generation took effect"
                else "native code generation did **not** take effect: the native columns measure the interpreter"
            table.insert(
                lines,
                string.format(
                    "- Native probe (a numeric loop): %.1f ms plain, %.1f ms with `--!native`, ratio %.2f: %s.",
                    summarize(plain).median * 1e3,
                    summarize(native).median * 1e3,
                    ratio,
                    verdict
                )
            )
        end
    end
    return lines
end

return formatRun
