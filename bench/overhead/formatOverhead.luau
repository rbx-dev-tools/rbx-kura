-- The measures of the record overhead as markdown: one summary table, then the parts of each
-- measure, largest first. Bytes are exact JSON lengths; the share is of the 4 MiB of a key.
local OverheadFormat = require("./OverheadFormat")
local OverheadTypes = require("./OverheadTypes")

local function share(bytes: number): string
    return string.format("%.3f %%", 100 * bytes / OverheadFormat.LIMIT_BYTES)
end

local function formatOverhead(measures: { OverheadTypes.Measure }): string
    local lines: { string } = {
        "| Library | Case | Record | Game's slices | Library | Share of 4 MiB |",
        "|---|---|---:|---:|---:|---:|",
    }
    for _, measure in measures do
        table.insert(
            lines,
            `| {measure.library} | {measure.case} | {measure.total} | {measure.game} | {measure.overhead} | {share(
                measure.overhead
            )} |`
        )
    end
    for _, measure in measures do
        table.insert(lines, "")
        table.insert(lines, `### {measure.library}, {measure.case}`)
        table.insert(lines, "")
        table.insert(lines, "| Field | Bytes | Share of 4 MiB |")
        table.insert(lines, "|---|---:|---:|")
        for _, part in measure.parts do
            table.insert(lines, `| \`{part.path}\` | {part.bytes} | {share(part.bytes)} |`)
        end
        table.insert(lines, `| braces and wrapping names | {measure.structure} | {share(measure.structure)} |`)
    end
    return table.concat(lines, "\n")
end

return formatOverhead
