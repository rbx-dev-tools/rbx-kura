-- The check of new tables only (requirements A10, E7; design 19.4). A property: over random edits
-- made as the library makes them (copy, change, restore sharing, freeze), some of them refused,
-- the check that walks only new tables refuses exactly what the full check refuses: a buffer in
-- the live value, a value a data store refuses, a size over the limit measured by the encoder.
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local checkSlice = require("./checkSlice")
local containsBuffer = require("../../libraries/containsBuffer")
local copyWithOrigins = require("../../libraries/copyWithOrigins")
local createPrng = require("../../../bench/sim/createPrng")
local declareSlice = require("./declareSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local encodeRobloxJson = require("../../../bench/fakes/encodeRobloxJson")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")
local restoreByOrigin = require("../../libraries/restoreByOrigin")

type Value = { [unknown]: unknown }

local SEEDS = 20
local EDITS = 300
local MAX_BYTES = 1500

-- What the check did before design 19.4: the whole value, every time, sized by the encoder.
local function fullCheck(value: unknown): SliceTypes.CheckRefusal?
    if containsBuffer(value) or not isStorable(value) then
        return "Invalid"
    end
    return if measureBytes(value, encodeRobloxJson) > MAX_BYTES then "TooLarge" else nil
end

local function anyTrue(_: unknown): boolean
    return true
end

-- A table of the value chosen at random, walking down from the root.
local function pick(prng: { integer: (min: number, max: number) -> number }, root: Value): Value
    local current = root
    for _ = 1, 3 do
        local children: { Value } = {}
        for _, item in current do
            if type(item) == "table" then
                table.insert(children, item :: Value) -- checked just above
            end
        end
        if #children == 0 or prng.integer(1, 3) == 1 then
            break
        end
        current = children[prng.integer(1, #children)]
    end
    return current
end

return function(spec: SpecTypes.Spec)
    spec.test("on random edits the check of new tables refuses exactly what the full check refuses", function(expect)
        local refusedCount, keptCount = 0, 0
        for seed = 1, SEEDS do
            local prng = createPrng(seed)
            local registry: SliceTypes.Registry =
                { slices = {}, order = {}, encodeJson = encodeRobloxJson, detectYields = true }
            local entry =
                declareSlice(registry, { key = "bag", default = {}, validate = anyTrue, maxBytes = MAX_BYTES })
            local value: Value = { items = { { name = "a", count = 1 } }, gold = 10 }
            deepFreeze(value)
            for edit = 1, EDITS do
                local origins: { [unknown]: unknown } = {}
                local copy = copyWithOrigins(value, origins) :: Value -- a deep copy of a Value is a Value
                local target = pick(prng, copy)
                local roll = prng.integer(1, 20)
                local length = #target
                if roll <= 5 then
                    target[`k{prng.integer(1, 6)}`] = prng.integer(-100, 100)
                elseif roll <= 8 then
                    target[`k{prng.integer(1, 6)}`] = { name = string.rep("x", prng.integer(0, 120)), count = 1 }
                elseif roll <= 10 and length > 0 then
                    -- table.remove, written out: `target` is typed as a map.
                    for index = prng.integer(1, length), length - 1 do
                        target[index] = target[index + 1]
                    end
                    target[length] = nil
                elseif roll <= 12 then
                    target[length + 1] = { name = "n", count = prng.integer(1, 9) }
                elseif roll == 13 then
                    target.bad = "\255"
                elseif roll == 14 then
                    target.bytes = buffer.create(4)
                elseif roll == 15 then
                    target[length + 2] = true
                elseif roll == 16 then
                    target.nan = 0 / 0
                elseif roll == 17 then
                    target[1] = "mixed"
                    target.name = "mixed"
                else
                    target.note = string.rep("y", prng.integer(0, 400))
                end
                local new = restoreByOrigin(copy, origins)
                deepFreeze(new)
                local incremental = checkSlice(entry, new)
                local expected = fullCheck(new)
                expect.equal(incremental, expected, `seed {seed}, edit {edit}`)
                if incremental == nil then
                    keptCount += 1
                    value = new :: Value -- restored from a copy of a Value
                else
                    refusedCount += 1
                end
            end
        end
        expect.truthy(refusedCount > 100 and keptCount > 1000, `{refusedCount} refused, {keptCount} kept`)
    end)

    spec.test("a slice over the limit by the estimate but not by the encoder is kept", function(expect)
        local registry: SliceTypes.Registry = { slices = {}, order = {}, encodeJson = encodeRobloxJson }
        -- A third: the estimate counts 17 significant digits, the encoder may write fewer.
        local exact = measureBytes({ 1 / 3 }, encodeRobloxJson)
        local entry = declareSlice(registry, { key = "n", default = {}, validate = anyTrue, maxBytes = exact })
        local value = { 1 / 3 }
        deepFreeze(value)
        expect.equal(checkSlice(entry, value), nil)
    end)
end
