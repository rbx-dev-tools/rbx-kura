-- The shape table (tables made and kept, items seen changed, drafts), from the first task of
-- `results`, and whether every other task and the `reference` (Lune) counted the same.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")

local function key(shape: ImmutTypes.ShapeRecord): string
    local parts = { shape.operation, tostring(shape.drafts) }
    for _, option in ImmutFormat.SHAPE_OPTIONS do
        table.insert(parts, `{shape.kept[option]}/{shape.seen[option]}`)
    end
    return table.concat(parts, " ")
end

local function formatShapes(results: ImmutTypes.Results, reference: ImmutTypes.Results?): { string }
    local options = table.concat(ImmutFormat.SHAPE_OPTIONS, " / ")
    local lines = {
        `| operation | new tables kept: {options} | items seen changed: {options} | drafts made (C) |`,
        "|---|---|---|---|",
    }
    local first = if #results.shapes > 0 then results.shapes[1].task else 0
    local mine: { [string]: boolean } = {}
    for _, shape in results.shapes do
        if shape.task == first then
            local kept, seen = {}, {}
            for _, option in ImmutFormat.SHAPE_OPTIONS do
                table.insert(kept, tostring(shape.kept[option]))
                table.insert(seen, tostring(shape.seen[option]))
            end
            table.insert(
                lines,
                `| {shape.operation} | {table.concat(kept, " / ")} | {table.concat(seen, " / ")} | {shape.drafts} |`
            )
            mine[key(shape)] = true
        end
    end
    local differ: { string } = {}
    for _, shape in results.shapes do
        if shape.task ~= first and not mine[key(shape)] then
            table.insert(differ, `task {shape.task}, {shape.operation}`)
        end
    end
    if reference ~= nil then
        for _, shape in reference.shapes do
            if not mine[key(shape)] then
                table.insert(differ, `Lune, {shape.operation}`)
            end
        end
    end
    table.insert(lines, "")
    table.insert(
        lines,
        if #differ == 0
            then "Every task counted the same" .. (if reference then ", and so did Lune." else ".")
            else `Counted differently: {table.concat(differ, "; ")}.`
    )
    return lines
end

return formatShapes
