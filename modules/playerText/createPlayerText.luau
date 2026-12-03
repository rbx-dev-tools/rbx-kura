-- Builds the player text module on an instance of the core (requirement E11, design 25). A slice
-- stores the raw text and its author (`entry`), and the game shows it through `show` or
-- `showAsync`, which filter it with `TextService` at display and keep the result in a cache of the
-- server, bounded and with an expiry. Filtered text is never written to a record. The module
-- registers no plug-in: it reads no zone and moves no value.
--
-- It filters with TextService of the engine the script runs on unless `config.filter` names
-- another, as a spec in Lune does.
--
--   local playerText = createPlayerText(store, { maxLength = 80 })
--   local sign = store.slice({ key = "sign", default = { text = "", author = 1 }, validate = playerText.isEntry })
--   local written = playerText.entry(message, player.UserId) -- stored by an update when ok
--   label.Text = playerText.showAsync(stored, viewer.UserId) or ""
local Kura = require("./roblox_packages/Kura")
local PlayerTextFormat = require("./PlayerTextFormat")
local PlayerTextTypes = require("./PlayerTextTypes")
local createRobloxTextFilter = require("./createRobloxTextFilter")
local isEntry = require("./isEntry")
local makeEntry = require("./makeEntry")
local show = require("./show")
local showAsync = require("./showAsync")

local function createPlayerText(store: Kura.Store, config: PlayerTextTypes.Config?): PlayerTextTypes.PlayerText
    local settings: PlayerTextTypes.Config = config or {}
    local services = Kura.internal.hostOf(store).services
    local filter = settings.filter
    if filter == nil then
        local engine = Kura.internal.findRobloxEngine()
        if engine == nil then
            error(PlayerTextFormat.NO_FILTER, 0)
        end
        filter = createRobloxTextFilter(engine.game:GetService("TextService"), engine.Enum.TextFilterContext)
    end
    assert(filter ~= nil, "a filter, given or built")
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
        entry = function(text: string, author: number): Kura.Result<PlayerTextTypes.Entry>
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
