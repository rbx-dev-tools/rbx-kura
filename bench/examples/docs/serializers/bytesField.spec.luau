local SpecTypes = require("../../../spec/SpecTypes")
local bytesField = require("./bytesField")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a string of bytes is stored as a buffer and read back as the same string", function(expect)
        local opened = openStore()
        local plot = bytesField(opened.store)
        expect.truthy(opened.store.loadAsync(USER).ok)
        local bytes = "\0\1\2\255"
        plot.update(USER, function(data)
            return { name = data.name, thumbnail = bytes }
        end)
        expect.equal(opened.store.saveAsync(USER), "Saved")
        local stored = opened.stored(USER).data :: { plot: { thumbnail: unknown } } -- the shape just saved
        expect.equal(type(stored.plot.thumbnail), "buffer")
        local read = opened.store.read(USER, plot)
        -- Compared field by field: the encoder of `expect` does not take bytes that are not UTF-8.
        expect.truthy(read ~= nil and read.thumbnail == bytes and read.name == "My plot", "the same string comes back")
    end)
end
