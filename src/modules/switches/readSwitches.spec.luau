local SpecTypes = require("../../../bench/spec/SpecTypes")
local readSwitches = require("./readSwitches")

return function(spec: SpecTypes.Spec)
    spec.test("an absent key gives the defaults", function(expect)
        local defaults = { shop = true, gifts = false }
        local switches = readSwitches(nil, defaults)
        expect.equal(switches, { shop = true, gifts = false })
        expect.truthy(switches ~= defaults, "a table of its own")
    end)

    spec.test("the stored switches go over the defaults", function(expect)
        expect.equal(
            readSwitches({ shop = false, trades = true }, { shop = true, gifts = true }),
            { shop = false, trades = true, gifts = true }
        )
    end)

    spec.test("entries that are not a switch are left out", function(expect)
        local stored = { shop = true, testers = { u1234567890 = "fresh" }, [1] = true, note = "x" }
        expect.equal(readSwitches(stored, {}), { shop = true })
    end)

    spec.test("a value that is not a table cannot be read", function(expect)
        expect.equal(readSwitches("on", { shop = true }), nil)
        expect.equal(readSwitches(1, {}), nil)
        expect.equal(readSwitches(true, {}), nil)
    end)

    spec.test("the defaults are not changed", function(expect)
        local defaults = { shop = true }
        readSwitches({ shop = false }, defaults)
        expect.equal(defaults, { shop = true })
    end)
end
