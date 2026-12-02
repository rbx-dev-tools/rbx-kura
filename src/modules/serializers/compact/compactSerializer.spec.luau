-- The compact serializer stores a buffer, reads it back, runs an inner serializer around it, and still reads
-- the plain form a slice stored before it was turned on.
local SpecTypes = require("../../../../bench/spec/SpecTypes")
local compactSerializer = require("./compactSerializer")
local isStorable = require("../../../libraries/isStorable")
local plainSerializer = require("./plainSerializer")

type Point = { x: number, y: number }

return function(spec: SpecTypes.Spec)
    spec.test("a slice value goes through a buffer and back", function(expect)
        local value = { coins = 12, items = { "sword", "shield" } }
        local serializer = compactSerializer(plainSerializer(value))
        local stored = serializer.serialize(value)
        expect.equal(type(stored), "buffer")
        expect.equal(isStorable(stored), true)
        expect.equal(serializer.deserialize(stored), value)
        expect.equal(serializer.deserialize({ coins = 3 }), { coins = 3 }, "the plain form, stored before")
    end)

    spec.test("an inner serializer runs first on encode and last on decode", function(expect)
        local inner = {
            serialize = function(point: Point): unknown
                return { point.x, point.y }
            end,
            deserialize = function(stored: unknown): Point
                local list = stored :: { number } -- the form `serialize` above writes
                return { x = list[1], y = list[2] }
            end,
        }
        local serializer = compactSerializer(inner)
        local stored = serializer.serialize({ x = 3, y = -4.5 })
        expect.equal(type(stored), "buffer")
        expect.equal(serializer.deserialize(stored), { x = 3, y = -4.5 })
        expect.fails(function()
            serializer.deserialize(buffer.create(1))
        end, "a corrupt buffer")
    end)
end
