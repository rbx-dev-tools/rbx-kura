-- One hook that answers a reason or nothing (requirement A14), as every caller asks it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local askHook = require("./askHook")

local function brokenRule(): PlayerDataTypes.Reason?
    error("broken rule")
end

return function(spec: SpecTypes.Spec)
    spec.test("a reason is answered, nothing is nothing, and neither is reported", function(expect)
        local raised: { string } = {}
        local function raise(message: string)
            table.insert(raised, message)
        end
        local refused = askHook(false, raise, "a hook", function(): PlayerDataTypes.Reason?
            return "Limited"
        end)
        expect.equal(refused, { reason = "Limited", raised = false })
        local passed = askHook(false, raise, "a hook", function(): PlayerDataTypes.Reason?
            return nil
        end)
        expect.equal(passed, { reason = nil, raised = false })
        expect.equal(raised, {})
    end)

    spec.test("a hook that raises is reported with its stack, and the caller is told", function(expect)
        local raised: { string } = {}
        local answer = askHook(false, function(message: string)
            table.insert(raised, message)
        end, 'moveBlocked of the plug-in "p"', brokenRule)
        expect.equal(answer, { reason = nil, raised = true })
        expect.truthy(string.find(raised[1], 'moveBlocked of the plug-in "p" raised: ', 1, true) == 1, raised[1])
        expect.truthy(string.find(raised[1], "broken rule", 1, true) ~= nil, raised[1])
        expect.truthy(string.find(raised[1], "brokenRule", 1, true) ~= nil, "the stack of the raise")
    end)

    spec.test("an answer that is not a reason refuses nothing, and is reported", function(expect)
        local raised: { string } = {}
        local odds: { unknown } = { true, {} }
        for _, odd in odds do
            -- The defect under test: an answer outside `Reason?`, which a typed hook cannot give.
            local hook = (
                function(): unknown
                    return odd
                end :: unknown
            ) :: () -> PlayerDataTypes.Reason?
            local answer = askHook(false, function(message: string)
                table.insert(raised, message)
            end, "a hook", hook)
            expect.equal(answer, { reason = nil, raised = false })
        end
        expect.equal(#raised, 2)
        expect.truthy(string.find(raised[1], "a hook answered true, which is not a reason", 1, true) ~= nil, raised[1])
        local quiet = askHook(
            false,
            function(message: string)
                table.insert(raised, message)
            end,
            "a hook",
            (
                    function(): unknown
                        return false
                    end :: unknown
                ) :: () -> PlayerDataTypes.Reason?
        )
        expect.equal(quiet, { reason = nil, raised = false })
        expect.equal(#raised, 2, "false is a plain yes")
    end)

    spec.test("a hook that yields is reported as one that yielded, when the check is on", function(expect)
        local raised: { string } = {}
        local function raise(message: string)
            table.insert(raised, message)
        end
        local function yieldingRule(): PlayerDataTypes.Reason?
            coroutine.yield()
            return "Limited"
        end
        local answer = askHook(true, raise, 'moveBlocked of the plug-in "p"', yieldingRule)
        expect.equal(answer, { reason = nil, raised = true })
        expect.truthy(string.find(raised[1], 'moveBlocked of the plug-in "p" yielded: ', 1, true) == 1, raised[1])
        local plain = askHook(true, raise, "a hook", function(): PlayerDataTypes.Reason?
            return "Limited"
        end)
        expect.equal(plain, { reason = "Limited", raised = false })
        expect.equal(#raised, 1)
    end)
end
