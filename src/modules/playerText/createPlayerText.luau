-- Builds the player text module on an instance of the core (requirement E11, design 25). A slice
-- stores the raw text and its author (`entry`), and the game shows it through `show` or
-- `showAsync`, which filter it with `TextService` at display and keep the result in a cache of the
-- server, bounded and with an expiry. Filtered text is never written to a record. The module
-- registers no plug-in: it reads no zone and moves no value.
--
-- It filters with the text port of the services of the instance (`services.text`, TextService on
-- Roblox) unless `config.filter` names another, as a spec on the memory world does.
--
--   local playerText = createPlayerText(playerData, { maxLength = 80 })
--   local sign = playerData.slice({ key = "sign", default = { text = "", author = 1 }, validate = playerText.isEntry })
--   local written = playerText.entry(message, player.UserId) -- stored by an update when ok
--   label.Text = playerText.showAsync(stored, viewer.UserId) or ""
local PlayerDataTypes = require("../../PlayerDataTypes")
local PlayerTextFormat = require("./PlayerTextFormat")
local PlayerTextTypes = require("./PlayerTextTypes")
local isEntry = require("./isEntry")
local makeEntry = require("./makeEntry")
local show = require("./show")
local showAsync = require("./showAsync")

local function createPlayerText(
    playerData: PlayerDataTypes.PlayerData,
    config: PlayerTextTypes.Config?
): PlayerTextTypes.PlayerText
    local settings: PlayerTextTypes.Config = config or {}
    local services = playerData.host.services
    local filter = settings.filter or services.text
    if filter == nil then
        error(PlayerTextFormat.NO_FILTER, 0)
    end
    local state: PlayerTextTypes.State = {
        filter = filter,
        context = settings.context or PlayerTextFormat.DEFAULT_CONTEXT,
        maxLength = settings.maxLength or PlayerTextFormat.MAX_LENGTH,
        cacheSeconds = settings.cacheSeconds or PlayerTextFormat.CACHE_SECONDS,
        maxEntries = settings.maxEntries or PlayerTextFormat.MAX_ENTRIES,
        clock = services.clocks.clock,
        spawn = services.tasks.spawn,
        resume = services.tasks.resume,
        report = services.report,
        cache = {},
        order = {},
        filtering = {},
        showing = {},
    }
    return {
        entry = function(text: string, author: number): PlayerDataTypes.Result<PlayerTextTypes.Entry>
            return makeEntry(state, text, author)
        end,
        isEntry = isEntry,
        show = function(entry: PlayerTextTypes.Entry, viewer: number?): string?
            return show(state, entry, viewer)
        end,
        showAsync = function(entry: PlayerTextTypes.Entry, viewer: number?): string?
            return showAsync(state, entry, viewer)
        end,
    }
end

return createPlayerText
