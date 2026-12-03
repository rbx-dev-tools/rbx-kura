-- The text as a viewer may see it, or as everyone may, without waiting (design 25): what the cache
-- of the server holds, or nil. A text not filtered yet starts its filter in a thread of its own,
-- so a later call finds the result. Never yields.
local Kura = require("./roblox_packages/Kura")
local PlayerTextTypes = require("./PlayerTextTypes")
local cacheKeys = require("./cacheKeys")
local readShown = require("./readShown")
local showAsync = require("./showAsync")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function show(state: PlayerTextTypes.State, entry: PlayerTextTypes.Entry, viewer: number?): string?
    local key, viewerKey, call = cacheKeys(entry, viewer)
    local known: PlayerTextTypes.Known, text = readShown(state, key, viewerKey)
    if known == "missing" then
        if state.showing[call] == nil then
            state.spawn(function()
                showAsync(state, entry, viewer)
            end)
        end
    elseif known ~= "shown" and known ~= "failed" then
        exhaustiveMatch(known)
    end
    return text
end

return show
