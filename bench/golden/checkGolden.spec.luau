-- The golden records (requirement A35): every record a version wrote, this one's and each
-- release's, loads on today's build with no load refused and nothing lost.
local SpecTypes = require("../spec/SpecTypes")
local checkGolden = require("./checkGolden")
local findLost = require("./findLost")
local listGolden = require("./listGolden")
local writeGolden = require("./writeGolden")

return function(spec: SpecTypes.Spec)
    spec.test("every golden record loads on today's build, nothing lost", function(expect)
        local cases = listGolden()
        expect.truthy(#cases >= 4, "this version's records are written: lune run golden -- --write")
        for _, case in cases do
            expect.equal(checkGolden(case), {}, case.name)
        end
    end)

    spec.test("the cases of today cover the shapes the promise names", function(expect)
        local names: { string } = {}
        for _, case in writeGolden() do
            table.insert(names, case.name)
            expect.equal(checkGolden(case), {}, case.name)
        end
        expect.equal(names, { "released", "held", "migration", "records" })
    end)

    spec.test("a lost field or element is found, an added field is not", function(expect)
        local written = { owned = { sword = true }, items = { "potion", "map" } }
        expect.equal(findLost(written, { owned = { sword = true, shield = true }, items = { "potion", "map" } }), nil)
        expect.equal(
            findLost(written, { owned = {}, items = { "potion", "map" } }),
            "value.owned.sword: wrote true, read nil"
        )
        expect.equal(
            findLost(written, { owned = { sword = true }, items = { "potion" } }),
            "value.items: wrote 2 elements, read 1"
        )
        expect.equal(findLost({ level = 7 }, 7), "value: wrote a table, read 7")
    end)
end
