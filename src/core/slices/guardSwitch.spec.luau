local SpecTypes = require("../../../bench/spec/SpecTypes")
local guardSwitch = require("./guardSwitch")

return function(spec: SpecTypes.Spec)
    spec.test("a rolloutSwitch that raises or yields is unreadable, and warned", function(expect)
        local warnings = 0
        local function warn(_: string)
            warnings += 1
        end
        expect.equal(guardSwitch(nil, true, warn), nil)
        local raising = guardSwitch(function(_: string): boolean?
            error("not ready")
        end, true, warn)
        local yielding = guardSwitch(function(_: string): boolean?
            coroutine.yield()
            return true
        end, true, warn)
        local on = guardSwitch(function(name: string): boolean?
            return name == "a"
        end, true, warn)
        assert(raising ~= nil and yielding ~= nil and on ~= nil, "no guard")
        expect.equal(raising("a"), nil)
        expect.equal(yielding("a"), nil)
        expect.equal(warnings, 2)
        expect.equal(on("a"), true)
        expect.equal(on("b"), false)
    end)
end
