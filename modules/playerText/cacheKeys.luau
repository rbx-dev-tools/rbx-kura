-- The keys of a text in the cache of a server: the text by its author, the viewer ("*" for
-- everyone), and the call for that viewer. A viewer key holds no "|", so the last key reads back
-- unambiguously whatever the text holds.
local PlayerTextFormat = require("./PlayerTextFormat")
local PlayerTextTypes = require("./PlayerTextTypes")

local function cacheKeys(entry: PlayerTextTypes.Entry, viewer: number?): (string, string, string)
    local key = `{entry.author}:{entry.text}`
    local viewerKey = if viewer ~= nil then tostring(viewer) else PlayerTextFormat.EVERYONE
    return key, viewerKey, `{viewerKey}|{key}`
end

return cacheKeys
