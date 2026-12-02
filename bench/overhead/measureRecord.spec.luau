-- The measure of a record splits its JSON length exactly between the game's slices, the parts of
-- the overhead and the structure.
local OverheadTypes = require("./OverheadTypes")
local SpecTypes = require("../spec/SpecTypes")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local measureRecord = require("./measureRecord")

local LAYOUT: OverheadTypes.Layout =
    { library = "profilestore", dataField = "Data", metaField = "MetaData", libraryKeys = { Ids = true } }

local function sum(measure: OverheadTypes.Measure): number
    local total = measure.game + measure.structure
    for _, part in measure.parts do
        total += part.bytes
    end
    return total
end

return function(spec: SpecTypes.Spec)
    spec.test("the game, the parts and the structure make the whole length", function(expect)
        local session: { unknown } = { 1, "job" }
        local record = {
            Data = { coins = { balance = 12 }, gems = 3, Ids = { "a", "b" } },
            MetaData = { Count = 4, Session = session },
            Flag = false,
        }
        local measure = measureRecord(record, LAYOUT, "typical", encodeRobloxJson)
        expect.equal(measure.total, #encodeRobloxJson(record))
        expect.equal(sum(measure), measure.total)
        expect.equal(measure.overhead, measure.total - measure.game)
        expect.equal(measure.game, #encodeRobloxJson({ coins = { balance = 12 }, gems = 3 }) - 2)
        expect.truthy(measure.structure >= 0, "the structure is not negative")
    end)

    spec.test("a library key inside the data counts as overhead, a game key never does", function(expect)
        local record = { Data = { Ids = { "a" } }, MetaData = {} }
        local measure = measureRecord(record, LAYOUT, "fresh", encodeRobloxJson)
        expect.equal(measure.game, 0)
        expect.equal(measure.parts[1].path, "Data.Ids")
        expect.equal(measure.parts[1].bytes, #'"Ids":["a"],')
        expect.equal(sum(measure), measure.total)
    end)

    spec.test("the parts come largest first", function(expect)
        local record = { Data = {}, MetaData = { a = 1, b = "a longer value" } }
        local measure = measureRecord(record, LAYOUT, "fresh", encodeRobloxJson)
        expect.equal(measure.parts[1].path, "MetaData.b")
        expect.equal(measure.parts[2].path, "MetaData.a")
    end)
end
