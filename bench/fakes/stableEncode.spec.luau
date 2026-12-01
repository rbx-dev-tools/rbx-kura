local DataStoreFormat = require("./DataStoreFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local createPrng = require("../sim/createPrng")
local encodeStrictly = require("./encodeStrictly")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")
local stableEncode = require("./stableEncode")

-- Pieces of strings: plain text, every byte `%q` escapes, valid multi-byte UTF-8 and bytes that
-- are not valid UTF-8.
local PIECES = { "a", "Zz", "key", " ", '"', "\\", "\n", "\r", "\0", "\t", "\127", "é", "€", "😀", "\255", "\192" }
local NUMBERS = { 0, -0, 1, -1, 0.1, 1 / 3, 2 ^ 53, 2 ^ 53 + 2, 1e300, -1e-300, 5e-324, math.huge, -math.huge, 0 / 0 }

local function randomString(random: SimTypes.Prng): string
    local parts: { string } = {}
    for _ = 1, random.integer(0, 6) do
        table.insert(parts, PIECES[random.integer(1, #PIECES)])
    end
    return table.concat(parts)
end

-- A value of every shape a library could hand a data store, refusable ones included.
local function randomValue(random: SimTypes.Prng, depth: number): unknown
    local kind = random.integer(1, if depth > 0 then 12 else 6)
    if kind == 1 then
        return random.chance(0.5)
    elseif kind == 2 then
        return NUMBERS[random.integer(1, #NUMBERS)]
    elseif kind == 3 then
        return random.integer(-1000, 1000) + (if random.chance(0.3) then random.next() else 0)
    elseif kind <= 5 then
        return randomString(random)
    elseif kind == 6 then
        if random.chance(0.3) then
            -- A buffer, which the service keeps as an object around its bytes in base64.
            local bytes = buffer.create(random.integer(0, 7))
            for offset = 0, buffer.len(bytes) - 1 do
                buffer.writeu8(bytes, offset, random.integer(0, 255))
            end
            return bytes
        end
        return if random.chance(0.1) then print else nil
    end
    local fields: { [unknown]: unknown } = {}
    local size = random.integer(0, 5)
    if kind <= 8 then
        for index = 1, size do
            fields[index] = randomValue(random, depth - 1)
        end
    else
        for _ = 1, size do
            fields[randomString(random)] = randomValue(random, depth - 1)
        end
    end
    -- Now and then, what a data store refuses: a hole, a key of another kind, a cycle.
    if random.chance(0.08) then
        fields[size + 2] = 1
    end
    if random.chance(0.05) then
        fields[true] = 1
    end
    if random.chance(0.05) then
        fields[1.5] = 1
    end
    if random.chance(0.04) then
        fields.self = fields
    end
    return fields
end

local function same(expect: SpecTypes.Expect, value: unknown, what: string): boolean
    local fastOk, fast = pcall(stableEncode, value)
    local strictOk, strict = pcall(encodeStrictly, value)
    expect.equal(fastOk, strictOk, `{what}: one refuses, the other does not`)
    expect.truthy(fast == strict, `{what}: {tostring(fast)} instead of {tostring(strict)}`)
    return strictOk
end

return function(spec: SpecTypes.Spec)
    spec.test("gives the bytes and the errors of the reference encoder on random values", function(expect)
        local random = createPrng(20261130)
        local accepted, refused = 0, 0
        for index = 1, 20000 do
            if same(expect, randomValue(random, 3), `value {index}`) then
                accepted += 1
            else
                refused += 1
            end
        end
        -- Both outcomes must be common, or the comparison proves little.
        expect.truthy(accepted > 5000, `{accepted} values accepted`)
        expect.truthy(refused > 5000, `{refused} values refused`)
    end)

    spec.test("gives the same bytes after it forgot what it remembered", function(expect)
        for index = 1, DataStoreFormat.ENCODE_MEMORY_ENTRIES + 10 do
            same(expect, { value = index / 7, [`key{index}`] = index }, `value {index}`)
        end
    end)

    spec.test("gives the same bytes for long strings, past its budget of bytes", function(expect)
        local size = DataStoreFormat.ENCODE_MEMORY_BYTES // 128
        for index = 1, 140 do
            local text = string.rep(string.char(48 + index % 64), size - 2 - index) .. '"\n' .. string.rep("x", index)
            same(expect, { note = text }, `long string {index}`)
            same(expect, { again = text }, `long string {index} again`)
        end
    end)

    spec.test("gives the bytes of the reference encoder on every value of recorded runs", function(expect)
        local count = 0
        for _, case in { { "profilestore", "soup" }, { "naive-modules", "refusedString" } } do
            for _, scenario in scenarios do
                if scenario.name == case[2] then
                    local result = runScenario(scenario, adapterFactories[case[1]](), 1)
                    for _, event in result.world.history.events do
                        if event.value ~= nil then
                            count += 1
                            same(expect, event.value, `{case[2]} event {event.seq}`)
                        end
                    end
                end
            end
        end
        expect.truthy(count > 1000, "the runs recorded values")
    end)
end
