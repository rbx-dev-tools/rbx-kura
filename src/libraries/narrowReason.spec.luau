local SpecTypes = require("../../bench/spec/SpecTypes")
local narrowReason = require("./narrowReason")

type Small = "Busy" | "Closed"

return function(spec: SpecTypes.Spec)
    spec.test("a listed reason comes back as it is, and nothing is told", function(expect)
        local told: { string } = {}
        local allowed: { Small } = { "Busy", "Closed" }
        expect.equal(
            narrowReason("Closed", allowed, "call", function(message: string)
                table.insert(told, message)
            end),
            "Closed"
        )
        expect.equal(#told, 0)
    end)

    spec.test("an unlisted reason is told with the call's name, and the first entry stands in", function(expect)
        local told: { string } = {}
        local allowed: { Small } = { "Busy", "Closed" }
        expect.equal(
            narrowReason("Corrupt", allowed, "someCall", function(message: string)
                table.insert(told, message)
            end),
            "Busy"
        )
        expect.equal(told, { 'someCall answered the reason "Corrupt", which its type does not list (A13)' })
    end)
end
