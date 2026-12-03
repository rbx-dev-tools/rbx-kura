-- The text filter of the player text module over Roblox's `TextService` (design 25), built over
-- the engine (`Kura.internal.findRobloxEngine`) when the game gives no `filter`.
--
-- Both are `any` here: this repository is analysed on the standard platform, which knows no
-- Roblox type, and the module must load in Lune.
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
