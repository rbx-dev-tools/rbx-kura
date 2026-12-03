local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local apiKura = require("./apiKura")
local worldLibrary = require("../worldLibrary")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the calls of the Kura entry answer what their comments say", function(expect)
        local world = Testing.createMemoryWorld()
        local shown = apiKura(worldLibrary(world))
        world.players("server-a").join(USER)
        expect.equal(shown.store.read(USER, shown.plot), { name = "My plot", thumbnail = "" })
        expect.equal(shown.store.read(USER, shown.bag), { items = {} })
        local bytes = buffer.create(2) -- one buffer: the update runs twice in tests
        -- any: the spec hands the slice a value its type forbids, to see its validator refuse it.
        local edited = shown.notes.update(USER, function(): any
            return { text = bytes }
        end)
        expect.equal(edited.ok, false, "a buffer is refused")
        expect.equal(#shown.templates, 1)
        expect.equal(shown.templates[1].store, "mygame")
        expect.equal(shown.templates[1].key, "u{UserId}")
        world.players("server-a").leave(USER)
        expect.equal(shown.store.sessionOf(USER), nil, "released on leave")
        expect.equal(world.failures, {})
    end)
end
