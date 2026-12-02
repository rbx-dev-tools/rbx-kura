local ResultTypes = require("./ResultTypes")
local SpecTypes = require("../bench/spec/SpecTypes")
local advice = require("./advice")
local readReasons = require("../bench/libraries/readReasons")

local ADVICES = { "retry", "tell", "ignore", "fix", "operator" }

return function(spec: SpecTypes.Spec)
    spec.test("each advice answers its reasons", function(expect)
        local cases: { { reason: ResultTypes.Reason, expected: ResultTypes.Advice } } = {
            { reason = "NotLoaded", expected = "retry" },
            { reason = "NotConfirmed", expected = "retry" },
            { reason = "Busy", expected = "retry" },
            { reason = "Refused", expected = "tell" },
            { reason = "Limited", expected = "tell" },
            { reason = "OnHold", expected = "tell" },
            { reason = "Releasing", expected = "ignore" },
            { reason = "Duplicate", expected = "ignore" },
            { reason = "Left", expected = "ignore" },
            { reason = "Invalid", expected = "fix" },
            { reason = "Raised", expected = "fix" },
            { reason = "WrongKind", expected = "fix" },
            { reason = "Corrupt", expected = "operator" },
            { reason = "NotGranted", expected = "operator" },
            { reason = "UnknownKeys", expected = "operator" },
        }
        for _, case in cases do
            expect.equal(advice(case.reason), case.expected, case.reason)
        end
    end)

    spec.test("every reason of the union answers one of the five", function(expect)
        local all = readReasons()
        expect.truthy(#all > 30, "the union is read")
        for _, reason in all do
            -- Luau cannot tell that a text read from the union's own source is one of its members.
            local answered = advice((reason :: unknown) :: ResultTypes.Reason)
            expect.truthy(table.find(ADVICES, answered), reason)
        end
    end)
end
