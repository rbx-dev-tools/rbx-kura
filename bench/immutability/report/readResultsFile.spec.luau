local SpecTypes = require("../../spec/SpecTypes")
local readResultsFile = require("./readResultsFile")
local serde = require("@lune/serde")

local function decode(json: string): unknown
    return serde.decode("json", json)
end

return function(spec: SpecTypes.Spec)
    spec.test("a results file is read with its tasks and its records as they are", function(expect)
        local file = readResultsFile(
            '{"suite":"immutability-engine","simulated":true,"tasks":[{"state":"COMPLETE","seconds":95},'
                .. '{"state":"FAILED","error":"timeout"},7],"records":[{"kind":"end"},{"kind":"meta"}]}',
            decode
        )
        expect.equal(file, {
            suite = "immutability-engine",
            simulated = true,
            tasks = { { state = "COMPLETE", seconds = 95 }, { state = "FAILED", error = "timeout", seconds = 0 } },
            records = { { kind = "end" }, { kind = "meta" } },
        })
    end)

    spec.test("anything else is not a results file", function(expect)
        expect.equal(readResultsFile("not json", decode), nil)
        expect.equal(readResultsFile('{"records":[]}', decode), nil, "no suite")
        expect.equal(readResultsFile('{"suite":"x"}', decode), nil, "no records")
    end)
end
