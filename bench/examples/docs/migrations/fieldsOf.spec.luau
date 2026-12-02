local SpecTypes = require("../../../spec/SpecTypes")
local fieldsOf = require("./fieldsOf")

return function(spec: SpecTypes.Spec)
    spec.test("a table is read as its fields, anything else as no field", function(expect)
        local value = { gold = 3 }
        expect.equal(fieldsOf(value), { gold = 3 })
        expect.equal(fieldsOf(nil), {})
        expect.equal(fieldsOf(7), {})
    end)
end
