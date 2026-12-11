-- The values of a run's choices, as the report of an exploration prints them and as the key that
-- matches a seeded run to an explored case: `[2 5 0]`.
local SimTypes = require("../sim/SimTypes")

local function choiceText(choices: { SimTypes.Choice }): string
    local values: { string } = {}
    for _, choice in choices do
        table.insert(values, string.format("%d", choice.value))
    end
    return `[{table.concat(values, " ")}]`
end

return choiceText
