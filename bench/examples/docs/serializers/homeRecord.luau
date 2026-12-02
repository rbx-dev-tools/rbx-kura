-- Slices and operations page, Saving Roblox types: the combinators build the serializer of a
-- table from the serializers of its fields. `record` sends the fields it names through theirs and
-- keeps the others as they are; `array` applies one to every item of a list.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

type Vector3 = DocsTypes.Vector3

return function(store: Kura.Store, Vector3: DocsTypes.Vector3Class)
    --- page
    local serializers = Kura.serializers

    -- One Vector3, written once and used for every field that holds one.
    local vector3: Kura.Serializer<Vector3> = {
        serialize = function(value: Vector3): unknown
            return { value.X, value.Y, value.Z }
        end,
        deserialize = function(stored: unknown): Vector3
            local p = stored :: { number }
            return Vector3.new(p[1], p[2], p[3])
        end,
    }

    local DEFAULT_HOME = { name = "Home", spawn = Vector3.new(0, 5, 0), lamps = {} :: { Vector3 } }

    local home = store.slice({
        key = "home",
        default = DEFAULT_HOME,
        serializer = serializers.record(DEFAULT_HOME, {
            spawn = vector3, -- one Vector3
            lamps = serializers.array(vector3), -- a list of them
            -- `name` is a string: stored as it is
        }),
    })
    --- end
    return home
end
