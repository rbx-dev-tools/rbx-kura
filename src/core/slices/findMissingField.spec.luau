-- The path of a field missing inside a table of a default (requirement A2).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local findMissingField = require("./findMissingField")

return function(spec: SpecTypes.Spec)
    spec.test("the first missing field by name, with its path", function(expect)
        local default = { audio = { music = true, sfx = true, voice = true }, list = { { level = 1 } } }
        expect.equal(findMissingField({ audio = { music = false }, list = {} }, default), "audio.sfx")
        expect.equal(findMissingField({ list = {} }, default), "audio")
    end)

    spec.test("nothing missing, an extra field, and what lies in an array give nil", function(expect)
        local default = { audio = { music = true }, list = { { level = 1 } } }
        expect.equal(findMissingField({ audio = { music = false, old = 1 }, list = { {} } }, default), nil)
        expect.equal(findMissingField({ audio = 3, list = {} }, default), nil)
    end)
end
