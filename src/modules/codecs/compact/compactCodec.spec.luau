-- The compact codec stores a buffer, reads it back, runs an inner codec around it, and still reads
-- the plain form a slice stored before it was turned on.
local SpecTypes = require("../../../../bench/spec/SpecTypes")
local compactCodec = require("./compactCodec")
local isStorable = require("../../../libraries/isStorable")
local plainCodec = require("./plainCodec")

type Point = { x: number, y: number }

return function(spec: SpecTypes.Spec)
    spec.test("a slice value goes through a buffer and back", function(expect)
        local value = { coins = 12, items = { "sword", "shield" } }
        local codec = compactCodec(plainCodec(value))
        local stored = codec.encode(value)
        expect.equal(type(stored), "buffer")
        expect.equal(isStorable(stored), true)
        expect.equal(codec.decode(stored), value)
        expect.equal(codec.decode({ coins = 3 }), { coins = 3 }, "the plain form, stored before")
    end)

    spec.test("an inner codec runs first on encode and last on decode", function(expect)
        local inner = {
            encode = function(point: Point): unknown
                return { point.x, point.y }
            end,
            decode = function(stored: unknown): Point
                local list = stored :: { number } -- the form `encode` above writes
                return { x = list[1], y = list[2] }
            end,
        }
        local codec = compactCodec(inner)
        local stored = codec.encode({ x = 3, y = -4.5 })
        expect.equal(type(stored), "buffer")
        expect.equal(codec.decode(stored), { x = 3, y = -4.5 })
        expect.fails(function()
            codec.decode(buffer.create(1))
        end, "a corrupt buffer")
    end)
end
