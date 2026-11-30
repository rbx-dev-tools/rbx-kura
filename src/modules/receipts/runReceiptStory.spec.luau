local SpecTypes = require("../../../bench/spec/SpecTypes")
local runReceiptStory = require("./runReceiptStory")

return function(spec: SpecTypes.Spec)
    spec.test("two hundred seeded stories breach neither T5 nor E2", function(expect)
        for seed = 1, 200 do
            local breaches = runReceiptStory(seed, 120)
            expect.equal(breaches, {}, `seed {seed}`)
        end
    end)

    spec.test("the same seed gives the same story", function(expect)
        expect.equal(runReceiptStory(7, 60), runReceiptStory(7, 60))
    end)
end
