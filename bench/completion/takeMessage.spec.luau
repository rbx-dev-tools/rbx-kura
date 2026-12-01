-- Taking messages of the language server protocol off what was read so far.
local SpecTypes = require("../spec/SpecTypes")
local takeMessage = require("./takeMessage")

return function(spec: SpecTypes.Spec)
    spec.test("a whole message comes off, and what follows it stays", function(expect)
        local body, rest = takeMessage('Content-Length: 7\r\n\r\n{"a":1}Content-Length: 2')
        expect.equal(body, '{"a":1}')
        expect.equal(rest, "Content-Length: 2")
    end)

    spec.test("a message not whole yet stays as it is", function(expect)
        local body, rest = takeMessage('Content-Length: 7\r\n\r\n{"a"')
        expect.equal(body, nil)
        expect.equal(rest, 'Content-Length: 7\r\n\r\n{"a"')
        expect.equal((takeMessage("Content-Len")), nil, "a header not whole yet")
    end)

    spec.test("the length counts bytes, and a header with no length raises", function(expect)
        local body = takeMessage('Content-Length: 13\r\n\r\n{"s":"\u{e9}t\u{e9}"}')
        expect.equal(body, '{"s":"\u{e9}t\u{e9}"}')
        expect.fails(function()
            takeMessage("Content-Type: x\r\n\r\n{}")
        end)
    end)
end
