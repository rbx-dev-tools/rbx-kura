-- The filter port over Roblox's `TextService` (design 25): the only file of the module that touches
-- the engine. The game hands over the service and the enum:
--
--   createRobloxTextFilter(game:GetService("TextService"), Enum.TextFilterContext)
--
-- Both are `any` here for the reason `createRobloxServices` gives: this repository is analysed on
-- the standard platform, which knows no Roblox type, and the library must load in Lune.
local PlayerTextTypes = require("./PlayerTextTypes")

local function createRobloxTextFilter(
    textService: any, -- TextService: the standard platform has no Roblox type
    contexts: any -- Enum.TextFilterContext: likewise
): PlayerTextTypes.TextFilter
    return {
        filter = function(
            text: string,
            author: number,
            context: PlayerTextTypes.FilterContext
        ): PlayerTextTypes.FilteredText
            local result = textService:FilterStringAsync(text, author, contexts[context])
            return {
                broadcast = function(): string
                    return result:GetNonChatStringForBroadcastAsync()
                end,
                forUser = function(viewer: number): string
                    return result:GetNonChatStringForUserAsync(viewer)
                end,
            }
        end,
    }
end

return createRobloxTextFilter
