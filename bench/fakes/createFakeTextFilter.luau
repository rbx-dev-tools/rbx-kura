-- The filter port of the player text module on a simulated engine: what the fake claims of
-- `TextService:FilterStringAsync`, until the measurement `filterAbsentAuthor` says otherwise. It
-- accepts any author over 0, present or not, in either context, and hides nothing; an author of 0
-- raises.
local PlayerTextTypes = require("../../src/modules/playerText/PlayerTextTypes")

local function createFakeTextFilter(): PlayerTextTypes.TextFilter
    return {
        filter = function(text: string, author: number, _: PlayerTextTypes.FilterContext): PlayerTextTypes.FilteredText
            if author <= 0 then
                error("the author is not a user", 0)
            end
            return {
                broadcast = function(): string
                    return text
                end,
                forUser = function(_: number): string
                    return text
                end,
            }
        end,
    }
end

return createFakeTextFilter
