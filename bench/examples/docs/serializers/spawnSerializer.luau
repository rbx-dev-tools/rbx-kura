-- Slices and operations page, Saving Roblox types, option 2: the slice keeps a Vector3 and its
-- serializer turns it into numbers at each save and back at each load.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

type Vector3 = DocsTypes.Vector3

return function(store: Kura.Store, Vector3: DocsTypes.Vector3Class): Kura.Slice<{ position: Vector3 }>
    --- page
    type Spawn = { position: Vector3 }

    local spawn = store.slice<<Spawn>>({
        key = "spawn",
        default = { position = Vector3.new(0, 5, 0) },
        serializer = {
            -- At each save: what the game holds becomes what the data store keeps.
            serialize = function(value: Spawn): unknown
                local p = value.position
                return { x = p.X, y = p.Y, z = p.Z }
            end,
            -- At each load: what the data store kept becomes what the game holds.
            deserialize = function(stored: unknown): Spawn
                local p = stored :: { x: number, y: number, z: number } -- what serialize wrote
                assert(type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number", "a damaged spawn")
                return { position = Vector3.new(p.x, p.y, p.z) }
            end,
        },
    })
    --- end
    return spawn
end
