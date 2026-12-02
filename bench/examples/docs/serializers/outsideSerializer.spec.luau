-- The adapter of an outside serializer on the Serializers for Roblox types page: the stored form is a
-- buffer, it decodes back equal, and a stored form that is not a buffer is refused.
local SpecTypes = require("../../../spec/SpecTypes")
local serialized = require("./outsideSerializer")

return function(spec: SpecTypes.Spec)
    spec.test("a value goes to a buffer and back equal", function(expect)
        local home = { level = 7, name = "keep" }
        local stored = serialized.serialize(home)
        expect.equal(type(stored), "buffer")
        expect.equal(serialized.deserialize(stored), home)
        expect.fails(function()
            serialized.deserialize("not a buffer")
        end, "a string")
    end)
end
