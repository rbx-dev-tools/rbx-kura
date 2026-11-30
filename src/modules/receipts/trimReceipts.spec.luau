local SpecTypes = require("../../../bench/spec/SpecTypes")
local trimReceipts = require("./trimReceipts")

return function(spec: SpecTypes.Spec)
    spec.test("keeps the most recent receipts", function(expect)
        local receipts = { a = 1, b = 2, c = 3 }
        expect.equal(trimReceipts(receipts, 2), { b = 2, c = 3 })
        expect.equal(trimReceipts(receipts, 0), {})
        expect.equal(receipts, { a = 1, b = 2, c = 3 }, "the argument is not changed")
    end)

    spec.test("returns its argument when nothing has to go", function(expect)
        local receipts = { a = 1, b = 2, c = 3 }
        expect.truthy(trimReceipts(receipts, 3) == receipts, "same table")
        expect.truthy(trimReceipts(receipts, 10) == receipts, "same table")
    end)

    spec.test("decides between equal orders by the purchase id", function(expect)
        expect.equal(trimReceipts({ z = 1, y = 1, x = 1 }, 2), { x = 1, y = 1 })
    end)
end
