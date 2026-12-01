local CoreAdapterFormat = require("./CoreAdapterFormat")
local SpecTypes = require("../spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local createRecord = require("../../src/core/record/createRecord")
local createTemplate = require("../game/createTemplate")
local readCoreStored = require("./readCoreStored")
local tamperCoreRecord = require("./tamperCoreRecord")
local writeRecord = require("../../src/core/record/writeRecord")

-- A stored value of the core with the template in the game's slice, held by no one.
local function stored(): { [string]: unknown }
    local record = createRecord("job-1234567890:1", { build = "bench", server = "A", place = 1234567890, at = 0 })
    record.data[CoreAdapterFormat.SLICE_KEY] = createTemplate()
    return writeRecord(record)
end

return function(spec: SpecTypes.Spec)
    spec.test("a field the game declares is changed inside the game's slice", function(expect)
        local value = tamperCoreRecord(stored(), function(data)
            data.coins = "many"
        end)
        local read = readCoreStored(value)
        expect.equal(read.corrupt, true, "corrupt")
        expect.equal(read.unknown, {}, "unknown slices")
    end)

    spec.test("a field the game does not declare becomes a slice beside the game's", function(expect)
        local value = tamperCoreRecord(stored(), function(data)
            data.pets = { dragon = 3 }
        end)
        local read = readCoreStored(value)
        expect.equal(read.unknown, { "pets" }, "unknown slices")
        expect.equal(read.corrupt, false, "corrupt")
        expect.truthy(read.data ~= nil, "the game's data still reads")
    end)

    spec.test("a field the slice held that the template leaves out stays in the game's slice", function(expect)
        local start = stored()
        local slices = asTable(start.data)
        local game = if slices then asTable(slices[CoreAdapterFormat.SLICE_KEY]) else nil
        if game ~= nil then
            game.ground = { item49 = true }
        end
        local kept = readCoreStored(tamperCoreRecord(start, function(data)
            data.pets = { dragon = 3 }
        end))
        expect.equal(kept.unknown, { "pets" }, "only the added field is a slice of its own")
        local data = kept.data
        expect.truthy(
            data ~= nil and data.ground ~= nil and data.ground.item49 == true,
            "the item is still on the ground"
        )
    end)

    spec.test("a value that is not a record is left as it is", function(expect)
        local called = false
        local value = tamperCoreRecord("text", function()
            called = true
        end)
        expect.equal(value, "text")
        expect.equal(called, false, "change called")
        expect.equal(readCoreStored(value), {}, "read")
    end)
end
