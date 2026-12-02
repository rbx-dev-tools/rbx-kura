-- Slices and operations page, Saving Roblox types: the stored form of a slice changes, so its
-- serializer becomes a list. Entry 1 wrote the spawn as a map; entry 2, appended later, writes an
-- array. A record entry 1 wrote still loads with entry 1, and its next save writes entry 2.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

type Vector3 = DocsTypes.Vector3

return function(store: Kura.Store, Vector3: DocsTypes.Vector3Class, entries: number?)
    --- page
    type Spawn = { position: Vector3 }

    -- 1: the first format, as it wrote data. Never edited again.
    local asMap: Kura.AnySerializer = {
        serialize = function(value: Spawn): unknown
            local p = value.position
            return { x = p.X, y = p.Y, z = p.Z }
        end,
        deserialize = function(stored: unknown): Spawn
            local p = stored :: { x: number, y: number, z: number }
            return { position = Vector3.new(p.x, p.y, p.z) }
        end,
    }

    -- 2: the new format, appended: an array is shorter.
    local asArray: Kura.AnySerializer = {
        serialize = function(value: Spawn): unknown
            local p = value.position
            return { p.X, p.Y, p.Z }
        end,
        deserialize = function(stored: unknown): Spawn
            local p = stored :: { number }
            return { position = Vector3.new(p[1], p[2], p[3]) }
        end,
    }

    --- end
    local list = if entries == 1 then { asMap } else { asMap, asArray }
    --- page
    local spawn = store.slice<<Spawn>>({
        key = "spawn",
        default = { position = Vector3.new(0, 5, 0) },
        serializer = list, -- shown: serializer = { asMap, asArray },
    })
    --- end
    return spawn
end
