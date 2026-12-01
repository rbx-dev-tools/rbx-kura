-- The variants of a match fixture with one branch removed each (requirement A13): every variant
-- must fail the analysis, which proves the match is checked for exhaustiveness, branch by branch.
--
-- A branch is a line `if x == "Case" then` or `elseif x == "Case" then` and the one line of body
-- after it. Removing the first branch turns the `elseif` after it into an `if`. Returns the
-- variants by the case they lack, in the order of the file.
local AnalysisTypes = require("./AnalysisTypes")

local function removeBranches(source: string): { AnalysisTypes.Variant }
    local lines = string.split(source, "\n")
    local variants: { AnalysisTypes.Variant } = {}
    for index, line in lines do
        local keyword, case = string.match(line, '^%s*(e?l?s?e?if) [%w_]+ == "([%w_]+)" then$')
        if (keyword == "if" or keyword == "elseif") and case ~= nil then
            local kept: { string } = {}
            for other, text in lines do
                if other == index + 2 and keyword == "if" then
                    -- The branch after the first becomes the first.
                    table.insert(kept, (string.gsub(text, "^(%s*)elseif ", "%1if ", 1)))
                elseif other ~= index and other ~= index + 1 then
                    table.insert(kept, text)
                end
            end
            table.insert(variants, { case = case, source = table.concat(kept, "\n") })
        end
    end
    return variants
end

return removeBranches
