-- The writer ids of the shared mode (design 34.3): never the same twice on a server, and counted
-- per server, so a world the bench runs after another in the same process gets the same ids.
local SpecTypes = require("../../bench/spec/SpecTypes")
local newWriterId = require("./newWriterId")

return function(spec: SpecTypes.Spec)
    spec.test("a server never gets the same writer id twice", function(expect)
        local first = newWriterId("spec-writer-a")
        local second = newWriterId("spec-writer-a")
        expect.truthy(first ~= second, `{first} given twice`)
        expect.equal(string.sub(first, 1, #"spec-writer-a:"), "spec-writer-a:")
    end)

    spec.test("each server counts its own ids, whatever another server took before", function(expect)
        for _ = 1, 5 do
            newWriterId("spec-writer-b")
        end
        expect.equal(newWriterId("spec-writer-c"), "spec-writer-c:1")
        expect.equal(newWriterId("spec-writer-c"), "spec-writer-c:2")
    end)
end
