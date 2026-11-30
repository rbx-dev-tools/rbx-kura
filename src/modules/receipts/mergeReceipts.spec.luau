local SpecTypes = require("../../../bench/spec/SpecTypes")
local mergeReceipts = require("./mergeReceipts")

return function(spec: SpecTypes.Spec)
    spec.test("joins the stored receipts and those of memory", function(expect)
        expect.equal(mergeReceipts({ a = 1 }, { a = 1, b = 2 }, 10), { a = 1, b = 2 })
        expect.equal(mergeReceipts(nil, { b = 2 }, 10), { b = 2 })
    end)

    spec.test("never removes a stored receipt when memory has none", function(expect)
        expect.equal(mergeReceipts({ a = 1, b = 2 }, nil, 10), { a = 1, b = 2 })
        expect.equal(mergeReceipts({ a = 1, b = 2 }, {}, 10), { a = 1, b = 2 })
    end)

    spec.test("leaves no zone when there is no receipt", function(expect)
        expect.equal(mergeReceipts(nil, nil, 10), nil)
        expect.equal(mergeReceipts({}, {}, 10), nil)
        expect.equal(mergeReceipts("corrupt", 12, 10), nil)
    end)

    spec.test("trims to the most recent, so what memory dropped stays dropped", function(expect)
        local stored = { a = 1, b = 2, c = 3 }
        local memory = { b = 2, c = 3, d = 4 }
        expect.equal(mergeReceipts(stored, memory, 3), { b = 2, c = 3, d = 4 })
    end)

    spec.test("gives the same zone when it runs again on its own result", function(expect)
        local memory = { a = 1, b = 2 }
        local once = mergeReceipts({ a = 1 }, memory, 10)
        expect.equal(mergeReceipts(once, memory, 10), once)
    end)

    spec.test("changes neither of its arguments", function(expect)
        local stored, memory = { a = 1 }, { b = 2 }
        mergeReceipts(stored, memory, 1)
        expect.equal(stored, { a = 1 })
        expect.equal(memory, { b = 2 })
    end)
end
