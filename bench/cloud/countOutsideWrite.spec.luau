local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local countOutsideWrite = require("./countOutsideWrite")
local hasText = require("../libraries/hasText")

local function writeThatRaises(): boolean
    error("the transport broke")
end

return function(spec: SpecTypes.Spec)
    spec.test("a write taken counts as sent, a refused one as failed with no error", function(expect)
        local stats: CloudTypes.OutsideStats = { sent = 0, failed = 0 }
        countOutsideWrite(stats, function(): boolean
            return true
        end)
        countOutsideWrite(stats, function(): boolean
            return false
        end)
        expect.equal(stats, { sent = 2, failed = 1 })
    end)

    spec.test("a write that raised is counted, and the first error is kept with its stack", function(expect)
        local stats: CloudTypes.OutsideStats = { sent = 0, failed = 0 }
        countOutsideWrite(stats, writeThatRaises)
        countOutsideWrite(stats, function(): boolean
            error("a second error")
        end)
        expect.equal(stats.sent, 2, "sent")
        expect.equal(stats.failed, 2, "failed")
        local problem = stats.firstProblem or ""
        expect.truthy(hasText(problem, "the transport broke"), problem)
        expect.truthy(hasText(problem, "writeThatRaises"), `stack in {problem}`)
        expect.truthy(not hasText(problem, "a second error"), "only the first")
    end)
end
