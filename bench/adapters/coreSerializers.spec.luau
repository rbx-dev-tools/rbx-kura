-- The serializer list of the game's slice on the core: each entry gives back what it was given, and the
-- second stores the items as a sorted list.
local SpecTypes = require("../spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local coreSerializers = require("./coreSerializers")
local createTemplate = require("../game/createTemplate")
local readGameData = require("../game/readGameData")

return function(spec: SpecTypes.Spec)
    spec.test("each entry decodes what it encoded, items and unknown fields included", function(expect)
        for version, serializer in coreSerializers do
            local data = createTemplate()
            data.items = { b2 = true, a1 = true }
            data.coins = 7
            local value: { [unknown]: unknown } = asTable(data) or {}
            value.pets = "kept"
            local back: { [unknown]: unknown } = asTable(serializer.deserialize(serializer.serialize(value))) or {}
            local read = readGameData(back)
            expect.equal(read ~= nil, true, `entry {version}`)
            if read ~= nil then
                expect.equal(read.items.a1 and read.items.b2, true, `entry {version}`)
                expect.equal(read.coins, 7, `entry {version}`)
            end
            expect.equal(back.pets, "kept", `entry {version}`)
        end
    end)

    spec.test("the second entry stores the items as a sorted list of ids", function(expect)
        local data = createTemplate()
        data.items = { b2 = true, a1 = true }
        local stored: { [unknown]: unknown } = asTable(coreSerializers[2].serialize(data)) or {}
        local items: { [unknown]: unknown } = asTable(stored.items) or {}
        expect.equal(items[1], "a1")
        expect.equal(items[2], "b2")
        expect.equal(data.items.a1, true)
    end)
end
