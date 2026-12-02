-- One sorted list of every text of the lists of a map, and a copy that shares no list.
local SpecTypes = require("../../bench/spec/SpecTypes")
local copyLists = require("./copyLists")
local mergeLists = require("./mergeLists")

return function(spec: SpecTypes.Spec)
    spec.test("the lists of a map merge into one sorted list", function(expect)
        expect.equal(mergeLists({ swords = { "s-2", "s-1" }, shields = { "a-1" } }), { "a-1", "s-1", "s-2" })
        expect.equal(mergeLists({}), {})
    end)

    spec.test("a copy of a map of lists shares none of its lists", function(expect)
        local byName = { swords = { "s-1" } }
        local copy = copyLists(byName)
        table.insert(byName.swords, "late")
        expect.equal(copy, { swords = { "s-1" } })
    end)
end
