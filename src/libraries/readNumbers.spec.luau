local SpecTypes = require("../../bench/spec/SpecTypes")
local readNumbers = require("./readNumbers")

return function(spec: SpecTypes.Spec)
    spec.test("keeps the entries that are a purchase id and an order", function(expect)
        expect.equal(readNumbers({ a = 1, b = "2", [3] = 4, c = 5 }), { a = 1, c = 5 })
    end)

    spec.test("reads anything else as no receipt", function(expect)
        expect.equal(readNumbers(nil), {})
        expect.equal(readNumbers("receipts"), {})
        expect.equal(readNumbers(12), {})
    end)

    spec.test("returns a table of its own", function(expect)
        local zone = { a = 1 }
        local receipts = readNumbers(zone)
        receipts.b = 2
        expect.equal(zone, { a = 1 })
    end)
end
