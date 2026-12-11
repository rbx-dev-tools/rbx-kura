-- The epoch write 1 is decided on (design 6.1).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local storedEpoch = require("./storedEpoch")

return function(spec: SpecTypes.Spec)
    spec.test("the epoch of the owner, held or free, and 0 when there is no record", function(expect)
        local function record(owner: { [string]: unknown }): { [string]: unknown }
            return { format = 2, data = {}, meta = { owner = owner } }
        end
        expect.equal(storedEpoch(record({ sessionId = "job-a#1", epoch = 5, renewCount = 2 })), 5)
        expect.equal(storedEpoch(record({ epoch = 6, renewCount = 0 })), 6, "a free record keeps its epoch")
        expect.equal(storedEpoch(nil), 0, "an absent key")
        expect.equal(storedEpoch({ coins = 3 }), 0, "not a record")
    end)
end
