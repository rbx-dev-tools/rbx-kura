local SpecTypes = require("../spec/SpecTypes")
local parseOutputLines = require("./parseOutputLines")

local PASS = 'CONFORMANCE-RECORD {"kind":"case","name":"set then get","status":"pass","seconds":1.5,"errors":[]}'
local FAIL = 'CONFORMANCE-RECORD {"kind":"case","name":"refuses","status":"fail","message":"value: expected 1, got 2",'
    .. '"seconds":3,"errors":[{"op":"SetAsync","message":"104: Cannot store Array in data store."},{"op":7}]}'
local MEASURE = 'CONFORMANCE-RECORD {"kind":"measure","name":"callCosts","question":"Q4","fake":"both",'
    .. '"status":"measured","reading":"a cancelled call took 1","fields":{"spent":{"UpdateAsync":1}},"seconds":2}'
local NOTE = 'CONFORMANCE-RECORD {"kind":"note","case":"buffers","text":"zeros 1024: zbase64"}'
local DONE = 'CONFORMANCE-RECORD {"kind":"done","seconds":42}'

return function(spec: SpecTypes.Spec)
    spec.test("records are read from the prefixed lines, in order", function(expect)
        local output = parseOutputLines({ "a line of the server", PASS, FAIL, "", MEASURE, DONE })
        expect.equal(#output.cases, 2)
        expect.equal(output.cases[1].name, "set then get")
        expect.equal(output.cases[1].status, "pass")
        expect.equal(output.cases[1].message, nil)
        expect.equal(output.cases[2].status, "fail")
        expect.equal(output.cases[2].message, "value: expected 1, got 2")
        expect.equal(
            output.cases[2].errors,
            { { op = "SetAsync", message = "104: Cannot store Array in data store." } }
        )
        expect.equal(#output.measures, 1)
        expect.equal(output.measures[1].question, "Q4")
        expect.equal(output.measures[1].fields, { spent = { UpdateAsync = 1 } })
        expect.truthy(output.done, "the task reached its end")
        expect.equal(output.unreadable, 0)
    end)

    spec.test("a note of a case is read with the name of its case", function(expect)
        local output = parseOutputLines({ NOTE, 'CONFORMANCE-RECORD {"kind":"note","case":"buffers"}' })
        expect.equal(output.notes, { { kind = "note", case = "buffers", text = "zeros 1024: zbase64" } })
        expect.equal(output.unreadable, 1, "a note with no text")
    end)

    spec.test("a record behind a log prefix is still read", function(expect)
        local output = parseOutputLines({ "12:00:01.123  " .. PASS })
        expect.equal(#output.cases, 1)
    end)

    spec.test("a record printed and then returned counts once", function(expect)
        local output = parseOutputLines({ PASS, DONE, PASS, DONE })
        expect.equal(#output.cases, 1)
    end)

    spec.test("a task stopped half way has records and no end", function(expect)
        local output = parseOutputLines({ PASS })
        expect.equal(#output.cases, 1)
        expect.truthy(not output.done)
    end)

    spec.test("a prefixed line that is not a record is counted, not trusted", function(expect)
        local output = parseOutputLines({
            'CONFORMANCE-RECORD {"kind":"case","name":"cut sho',
            'CONFORMANCE-RECORD {"kind":"case","name":"no status"}',
            'CONFORMANCE-RECORD {"kind":"case","name":"odd","status":"maybe"}',
            'CONFORMANCE-RECORD {"kind":"other"}',
            "CONFORMANCE-RECORD 12",
        })
        expect.equal(#output.cases, 0)
        expect.equal(output.unreadable, 5)
    end)
end
