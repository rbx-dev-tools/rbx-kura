-- The stored form of a slice is reused while its live value is the same table (requirement E10).
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local declareSlice = require("./declareSlice")
local encodeSlices = require("./encodeSlices")

type Point = { x: number, y: number }

-- A registry with a slice that has a serializer, a slice with none and a slice that holds a number,
-- and the count of the calls of each serializer.
local function createRegistry(freezeValues: boolean): (SliceTypes.Registry, { [string]: number })
    local registry: SliceTypes.Registry = { slices = {}, order = {} }
    local calls: { [string]: number } = { position = 0, level = 0 }
    declareSlice(registry, {
        key = "position",
        default = { x = 0, y = 0 },
        freezeValues = freezeValues,
        serializer = {
            serialize = function(value: unknown): unknown
                calls.position += 1
                local point = value :: Point -- the slice's own value: a serializer is given it erased
                return `{point.x};{point.y}`
            end,
            deserialize = function(stored: unknown): unknown
                local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                return { x = tonumber(x), y = tonumber(y) }
            end,
        },
    })
    declareSlice(registry, { key = "bag", default = { apples = 0 } })
    declareSlice(registry, {
        key = "level",
        default = 1,
        serializer = {
            serialize = function(value: unknown): unknown
                calls.level += 1
                return `L{tostring(value)}`
            end,
            deserialize = function(stored: unknown): unknown
                return tonumber(string.sub(tostring(stored), 2))
            end,
        },
    })
    -- Declaring a slice checks its default, which runs its serializer: the counts start after that.
    calls.position, calls.level = 0, 0
    return registry, calls
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "a slice whose value is the same table reuses its stored form, and its serializer does not run",
        function(expect)
            local registry, calls = createRegistry(true)
            local position = table.freeze({ x = 3, y = -4 })
            local bag = table.freeze({ apples = 2 })
            local data: { [string]: unknown } = { position = position, bag = bag, level = 7 }

            local first, forms = encodeSlices(registry, data, {})
            expect.equal(first, { position = "3;-4", bag = { apples = 2 }, level = "L7" })
            expect.equal(calls, { position = 1, level = 1 })
            expect.truthy(rawequal(first.bag, bag), "a slice with no serializer is stored as it is")
            expect.truthy(rawequal(forms.bag.stored, bag), "and is its own form, not validated again while it stays")

            local second, kept = encodeSlices(registry, data, forms)
            expect.equal(second, first, "the same stored slices")
            expect.equal(calls, { position = 1, level = 1 }, "no serializer ran")
            expect.truthy(rawequal(kept.position, forms.position), "the form is carried to the next write")
        end
    )

    spec.test("a slice that changed is encoded alone", function(expect)
        local registry, calls = createRegistry(true)
        local data: { [string]: unknown } = { position = table.freeze({ x = 1, y = 1 }), bag = {}, level = 2 }
        local _, forms = encodeSlices(registry, data, {})
        data.position = table.freeze({ x = 1, y = 2 })
        local stored, kept = encodeSlices(registry, data, forms)
        expect.equal(stored.position, "1;2")
        expect.equal(calls, { position = 2, level = 1 }, "only the serializer of the slice that changed")
        expect.equal(kept.position.stored, "1;2")

        -- An equal value in another table is another value: identity decides, not content.
        data.position = table.freeze({ x = 1, y = 2 })
        encodeSlices(registry, data, kept)
        expect.equal(calls.position, 3)
    end)

    spec.test("without the freeze of values a table is encoded at every save", function(expect)
        local registry, calls = createRegistry(false)
        local position: Point = { x = 5, y = 5 }
        local data: { [string]: unknown } = { position = position, bag = {}, level = 3 }
        local _, forms = encodeSlices(registry, data, {})
        -- Nothing stops this change in place: the stored form of the last write would be stale.
        position.x = 6
        local stored = encodeSlices(registry, data, forms)
        expect.equal(stored.position, "6;5", "the change made in place reaches the key")
        expect.equal(calls, { position = 2, level = 1 }, "a number cannot change in place: its form is reused")
    end)
end
