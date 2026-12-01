-- The facts of the Luau table case, one row each, one column per source: "holds" or "does not".
-- Under the table, every fact a source saw otherwise than the first source (Lune), the outcome or
-- what was seen (an error text, a value), so a difference of runtime shows even when the fact
-- still holds.
local ImmutTypes = require("../ImmutTypes")

local function formatChecks(sources: { ImmutTypes.Source }): { string }
    local labels: { string } = {}
    local facts: { string } = {}
    local known: { [string]: boolean } = {}
    local seen: { { [string]: ImmutTypes.CheckRecord } } = {}
    for index, source in sources do
        table.insert(labels, source.label)
        local byFact: { [string]: ImmutTypes.CheckRecord } = {}
        for _, check in source.results.checks do
            if check.variant == source.variant and byFact[check.what] == nil then
                byFact[check.what] = check
                if not known[check.what] then
                    known[check.what] = true
                    table.insert(facts, check.what)
                end
            end
        end
        seen[index] = byFact
    end

    local lines = { `| fact | {table.concat(labels, " | ")} |`, "|---|" .. string.rep("---|", #labels) }
    local differences: { string } = {}
    for _, fact in facts do
        local texts: { string } = {}
        for index, byFact in seen do
            local check = byFact[fact]
            table.insert(texts, if check == nil then "-" elseif check.ok then "holds" else "**does not**")
            local first = seen[1][fact]
            if
                index > 1
                and check ~= nil
                and first ~= nil
                and (check.ok ~= first.ok or check.detail ~= first.detail)
            then
                table.insert(
                    differences,
                    `- {fact}: {labels[1]} saw \`{first.detail}\`, {labels[index]} saw \`{check.detail}\``
                )
            end
        end
        table.insert(lines, `| {fact} | {table.concat(texts, " | ")} |`)
    end
    table.insert(lines, "")
    if #differences == 0 then
        table.insert(lines, `Every source saw every fact the same way, down to the error texts.`)
    else
        table.insert(lines, "Seen differently:")
        table.insert(lines, "")
        table.move(differences, 1, #differences, #lines + 1, lines)
    end
    return lines
end

return formatChecks
