-- The text as a viewer may see it, or as everyone may, without waiting (design 25): what the cache
-- of the server holds, or nil. A text not filtered yet starts its filter in a thread of its own,
-- so a later call finds the result. Never yields.
local PlayerTextTypes = require("./PlayerTextTypes")
local cacheKeys = require("./cacheKeys")
local readShown = require("./readShown")
local showAsync = require("./showAsync")

local function show(state: PlayerTextTypes.State, entry: PlayerTextTypes.Entry, viewer: number?): string?
    local key, viewerKey, call = cacheKeys(entry, viewer)
    local known, text = readShown(state, key, viewerKey)
    if known == "missing" and state.showing[call] == nil then
        state.spawn(function()
            showAsync(state, entry, viewer)
        end)
    end
    return text
end

return show
