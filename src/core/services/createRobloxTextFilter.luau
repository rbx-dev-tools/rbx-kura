-- The text port of the services over Roblox's `TextService` (design 25), which the player text
-- module filters with. `createRobloxServices` builds it over the engine; a game may build it itself:
--
--   createRobloxTextFilter(game:GetService("TextService"), Enum.TextFilterContext)
--
-- Both are `any` here for the reason `createRobloxServices` gives: this repository is analysed on
-- the standard platform, which knows no Roblox type, and the library must load in Lune.
local ServiceTypes = require("./ServiceTypes")

local function createRobloxTextFilter(
    textService: any, -- TextService: the standard platform has no Roblox type
    contexts: any -- Enum.TextFilterContext: likewise
): ServiceTypes.TextFilter
    return {
        filter = function(text: string, author: number, context: ServiceTypes.FilterContext): ServiceTypes.FilteredText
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
