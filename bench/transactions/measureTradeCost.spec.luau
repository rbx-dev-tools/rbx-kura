-- The bench measure of the cost of a trade (design 36.9): 2 writes per participant record and 2
-- calls on the decision store, whatever the number of items.
local SpecTypes = require("../spec/SpecTypes")
local measureTradeCost = require("./measureTradeCost")

return function(spec: SpecTypes.Spec)
    spec.test("forty items cost the writes of one, for two, three and four instances", function(expect)
        for instances = 2, 4 do
            local one, oneTotal = measureTradeCost(instances, 1)
            local forty, fortyTotal = measureTradeCost(instances, 40)
            expect.equal(forty, one, `{instances} instances: the same calls, store by store`)
            expect.equal(oneTotal, fortyTotal, `{instances} instances: the same total`)
            expect.equal(oneTotal, 2 * instances + 2, `{instances} instances: 2 per record, 2 for the decision`)
        end
    end)
end
