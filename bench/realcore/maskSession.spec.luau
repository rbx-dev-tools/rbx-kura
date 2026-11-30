local SpecTypes = require("../spec/SpecTypes")
local digestText = require("./digestText")
local maskSession = require("./maskSession")

local JOB = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20"

return function(spec: SpecTypes.Spec)
    spec.test("the job id is replaced by its digest and the load is kept", function(expect)
        local masked = maskSession(`{JOB}#12`)
        expect.equal(masked, `{digestText(JOB)}#12`)
        expect.equal(string.find(masked, JOB, 1, true), nil, "the job id is not in it")
        expect.truthy(string.match(masked, "^%x%x%x%x%x%x%x%x#12$"), masked)
    end)

    spec.test("two sessions of one server share their first part, two servers do not", function(expect)
        local first, second = maskSession(`{JOB}#1`), maskSession(`{JOB}#2`)
        expect.equal(string.sub(first, 1, 8), string.sub(second, 1, 8))
        expect.truthy(first ~= second)
        expect.truthy(string.sub(maskSession("another-job#1"), 1, 8) ~= string.sub(first, 1, 8))
    end)

    spec.test("a text that is not a session id is digested whole", function(expect)
        expect.equal(maskSession("no separator"), digestText("no separator"))
    end)
end
