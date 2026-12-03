local SpecTypes = require("../../../spec/SpecTypes")
local apiSlice = require("./apiSlice")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the calls of the slice handle answer what their comments say", function(expect)
        local opened = openStore()
        local seen = apiSlice(opened.store, USER)
        expect.equal(seen[1], { ok = true, value = { music = false } })
        expect.equal(seen[2], { playSeconds = 30 }, "the play time was handed over at the save")
        expect.equal(opened.world.failures, {})
    end)
end
