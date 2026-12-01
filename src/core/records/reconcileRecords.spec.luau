-- Requirement N8, the repair tool: a listing of the player's own store against the index names
-- the keys no entry lists and the ready entries with no key, and leaves the entries under way.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local reconcileRecords = require("./reconcileRecords")

return function(spec: SpecTypes.Spec)
    spec.test("keys and index agree, or each difference is named", function(expect)
        local index = {
            s1 = { state = "ready", order = 1 },
            s2 = { state = "ready", order = 2 },
            s3 = { state = "creating", order = 3 },
            wplot = { state = "deleting", order = 4 },
        }
        expect.equal(reconcileRecords(index, { "s1", "s2", "wplot" }), { unlisted = {}, missing = {} })
        expect.equal(
            reconcileRecords(index, { "s1", "s9", "s3", "wa" }),
            { unlisted = { "s9", "wa" }, missing = { "s2" } }
        )
        expect.equal(reconcileRecords(nil, { "s1" }), { unlisted = { "s1" }, missing = {} })
        expect.equal(reconcileRecords({ s1 = { state = "lost", order = 1 } }, {}), { unlisted = {}, missing = {} })
    end)
end
