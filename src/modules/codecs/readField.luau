-- Reads one property of a value whose type the library cannot name: a Roblox datatype handed in
-- by the game (a Vector3, an EnumItem...). Returns nil when the value has no such property or
-- cannot be indexed at all. Callers check the type of what it returns.
local function readField(value: unknown, name: string): unknown
    local ok, field = pcall(function(): unknown
        -- The one cast that reads a datatype. The library is analysed with no Roblox type and runs
        -- in Lune too, so a Vector3 is only an opaque `V` here, a type Luau will not index. The
        -- pcall turns a value that cannot be indexed (a number) and a missing member (Roblox raises
        -- on one) into nil, and every caller checks the type of the result.
        return (value :: any)[name]
    end)
    return if ok then field else nil
end

return readField
