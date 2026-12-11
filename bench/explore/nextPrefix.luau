-- The step of a depth-first walk over the choices of a run: keep every choice before the last one
-- that has a value left, move that one to its next value, and let the run choose the rest (each
-- new choice starts at its first value). Nil when no choice has a value left: the tree is done.
local SimTypes = require("../sim/SimTypes")

local function nextPrefix(choices: { SimTypes.Choice }): { SimTypes.Choice }?
    for index = #choices, 1, -1 do
        local choice = choices[index]
        if choice.value < choice.width - 1 then
            local prefix = table.move(choices, 1, index - 1, 1, {})
            table.insert(prefix, { value = choice.value + 1, width = choice.width })
            return prefix
        end
    end
    return nil
end

return nextPrefix
