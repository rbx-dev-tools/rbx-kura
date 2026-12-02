-- Serializers for Roblox types page: an outside serializer plugged in as a serializer entry. The stand-in
-- below plays a library that writes a value into a buffer and reads it back; the page shows only
-- the adapter.
type Home = { level: number, name: string }

local Serializer = {
    serialize = function(value: Home): buffer
        local bytes = buffer.create(4 + #value.name)
        buffer.writeu32(bytes, 0, value.level)
        buffer.writestring(bytes, 4, value.name)
        return bytes
    end,
    deserialize = function(bytes: buffer): Home
        return { level = buffer.readu32(bytes, 0), name = buffer.readstring(bytes, 4, buffer.len(bytes) - 4) }
    end,
}

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(path.to.Kura)

-- Its stored form is a buffer, which a data store keeps as JSONEncode writes one. A live value
-- never holds the buffer: decode gives the serializer's value back.
local serialized: Kura.AnySerializer = {
    serialize = function(home: Home): unknown
        return Serializer.serialize(home)
    end,
    deserialize = function(stored: unknown): Home
        if type(stored) ~= "buffer" then
            error(`a stored home: expected a buffer, got a {typeof(stored)}`, 0)
        end
        return Serializer.deserialize(stored)
    end,
}

return serialized
--- end
