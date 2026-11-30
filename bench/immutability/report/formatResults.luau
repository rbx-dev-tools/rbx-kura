-- The report of the immutability study, in Markdown: the run, the time tables of each source, how
-- the sources compare, the comparisons after an operation, the heap, the shape and the Luau table
-- facts. `engine` is a run on Roblox servers (nil for a Lune pass alone); `lune` is the pass in
-- Lune it is read against.
local ImmutTypes = require("../ImmutTypes")
local formatChecks = require("./formatChecks")
local formatCompareTable = require("./formatCompareTable")
local formatHeapTable = require("./formatHeapTable")
local formatRatioTable = require("./formatRatioTable")
local formatRun = require("./formatRun")
local formatShapes = require("./formatShapes")
local formatTimeTable = require("./formatTimeTable")

local function formatResults(
    file: ImmutTypes.ResultsFile?,
    engine: ImmutTypes.Results?,
    lune: ImmutTypes.Results?,
    heading: string
): { string }
    local lines: { string } = {}
    local function section(title: string, body: { string })
        table.insert(lines, `{heading} {title}`)
        table.insert(lines, "")
        table.move(body, 1, #body, #lines + 1, lines)
        table.insert(lines, "")
    end

    local sources: { ImmutTypes.Source } = {}
    local luneSource: ImmutTypes.Source? = nil
    if lune ~= nil then
        local source: ImmutTypes.Source = { label = "Lune", results = lune, variant = "plain" }
        luneSource = source
        table.insert(sources, source)
    end
    local plain: ImmutTypes.Source? = nil
    local native: ImmutTypes.Source? = nil
    if engine ~= nil then
        local asIs: ImmutTypes.Source = { label = "engine", results = engine, variant = "plain" }
        local compiled: ImmutTypes.Source = { label = "engine --!native", results = engine, variant = "native" }
        plain, native = asIs, compiled
        table.insert(sources, asIs)
        table.insert(sources, compiled)
    end

    section("Runs", formatRun(file, engine, lune))
    local tables: { string } = {}
    for index, source in sources do
        if index > 1 then
            table.insert(tables, "")
        end
        local body = formatTimeTable(source)
        table.move(body, 1, #body, #tables + 1, tables)
    end
    section("Time of one operation, microseconds (median ±half the interquartile range)", tables)

    if plain ~= nil and native ~= nil then
        local ratios: { string } = {}
        if luneSource ~= nil then
            ratios = formatRatioTable(luneSource, plain)
            table.insert(ratios, "")
        end
        local nativeRatios = formatRatioTable(plain, native)
        table.move(nativeRatios, 1, #nativeRatios, #ratios + 1, ratios)
        section("How the sources compare", ratios)
    end
    section("Comparisons after an operation, microseconds (median)", formatCompareTable(sources))

    local heaps: { string } = {}
    for index, source in sources do
        if index <= 2 then -- the native code allocates as the plain code does
            if index > 1 then
                table.insert(heaps, "")
            end
            local body = formatHeapTable(source)
            table.move(body, 1, #body, #heaps + 1, heaps)
        end
    end
    section("Heap growth per operation, KB (largest round, a lower bound of the allocations)", heaps)

    local shapeOf = engine or lune
    if shapeOf ~= nil then
        section(
            "Shape of the new value (inventory of 2 000 items)",
            formatShapes(shapeOf, if engine then lune else nil)
        )
    end
    section("The Luau table facts", formatChecks(sources))
    return lines
end

return formatResults
