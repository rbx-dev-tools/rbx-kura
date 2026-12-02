-- Slices and operations page, Saving Roblox types: what a game sees when it puts a Vector3 in a
-- slice with no serializer. The declaration raises; the spec checks the message the page shows.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, Vector3: DocsTypes.Vector3Class)
    --- page
    -- A Vector3 straight in the default: refused when the slice is declared.
    local spawn = store.slice({ key = "spawn", default = { position = Vector3.new(0, 5, 0) } })
    --- end
    return spawn
end
