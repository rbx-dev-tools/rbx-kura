-- Slices and operations page, Saving Roblox types, option 1: the slice keeps plain numbers and the
-- game turns them into a Vector3 and back.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

type Vector3 = DocsTypes.Vector3

return function(store: Kura.Store, Vector3: DocsTypes.Vector3Class, player: DocsTypes.Player): () -> Vector3?
    --- page
    local spawn = store.slice({ key = "spawn", default = { x = 0, y = 5, z = 0 } })

    -- Saving: the Vector3 becomes three numbers.
    local function setSpawn(position: Vector3)
        spawn.update(player.UserId, function()
            return { x = position.X, y = position.Y, z = position.Z }
        end)
    end

    -- Loading: the three numbers become a Vector3 again.
    local function getSpawn(): Vector3?
        local saved = store.read(player.UserId, spawn)
        return if saved then Vector3.new(saved.x, saved.y, saved.z) else nil
    end

    --- end
    store.loadAsync(player.UserId)
    --- page
    setSpawn(Vector3.new(10, 5, 2))
    local back = getSpawn() -- the Vector3 10, 5, 2
    --- end
    return function()
        return back
    end
end
