-- Serializers for Roblox types page: the module a game copies. Each builder takes the constructor of
-- its datatype, so the module names no Roblox type and its specs run in Lune.
--- page
-- robloxSerializers.luau: serializers for ten Roblox datatypes, copied from the Kura docs. Once
-- an entry of a slice's serializer list uses one of them, its stored form must never change: edit a
-- copy under a new name instead, and append a new entry.
local Kura = require("../../../../src") -- shown: local Kura = require(path.to.Kura)

type Serializer<V> = Kura.Serializer<V>

local function isFinite(value: unknown): boolean
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- One property of a datatype, nil when it has none. The module is analysed with no Roblox type,
-- so a Vector3 is an opaque `V` that Luau will not index: hence the one cast, which every caller
-- checks the result of.
local function readField(value: unknown, name: string): unknown
    local ok, field = pcall(function(): unknown
        return (value :: any)[name] -- a datatype Luau cannot name here; the result is checked
    end)
    return if ok then field else nil
end

-- `typeof` takes the name as a parameter: a literal `typeof(value) == "CFrame"` would make the
-- analyser look for a type CFrame where there is none.
local function checkDatatype(value: unknown, datatype: string)
    if typeof(value) ~= datatype then
        error(`expected a {datatype}, got a {typeof(value)}`, 0)
    end
end

-- The numeric properties of a datatype, in order, for an encoder.
local function readNumbers(value: unknown, datatype: string, names: { string }): { number }
    checkDatatype(value, datatype)
    local numbers: { number } = {}
    for _, name in names do
        local field = readField(value, name)
        if type(field) ~= "number" or not isFinite(field) then
            error(`a {datatype} whose {name} is not a finite number`, 0)
        end
        table.insert(numbers, field)
    end
    return numbers
end

-- A stored array of finite numbers of one of the given lengths, for a decoder.
local function storedNumbers(stored: unknown, lengths: { number }, what: string): { number }
    if type(stored) ~= "table" then
        error(`{what}: expected an array of numbers, got a {type(stored)}`, 0)
    end
    local items = stored :: { [unknown]: unknown } -- a table, checked above
    local count = 0
    for key in items do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > #items then
            error(`{what}: expected an array, got the key {tostring(key)}`, 0)
        end
        count += 1
    end
    if count ~= #items or table.find(lengths, count) == nil then
        error(`{what}: expected {table.concat(lengths, " or ")} numbers, got {count}`, 0)
    end
    local numbers: { number } = {}
    for position = 1, count do
        local item = items[position]
        if type(item) ~= "number" or not isFinite(item) then
            error(`{what}: item {position} is not a finite number`, 0)
        end
        numbers[position] = item
    end
    return numbers
end

local function whole(value: number, what: string)
    if value % 1 ~= 0 then
        error(`{what} is not a whole number`, 0)
    end
end

local robloxSerializers = {}

-- Vector2 as { x, y }.
function robloxSerializers.vector2<V>(new: (x: number, y: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "Vector2", { "X", "Y" })
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 2 }, "a stored Vector2")
            return new(n[1], n[2])
        end,
    }
end

-- Vector3 as { x, y, z }.
function robloxSerializers.vector3<V>(new: (x: number, y: number, z: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "Vector3", { "X", "Y", "Z" })
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 3 }, "a stored Vector3")
            return new(n[1], n[2], n[3])
        end,
    }
end

-- CFrame as { x, y, z } when it does not rotate, else its twelve components (GetComponents),
-- which give it back exactly.
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
type CFrameNew<V> = (
    x: number,
    y: number,
    z: number,
    r00: number,
    r01: number,
    r02: number,
    r10: number,
    r11: number,
    r12: number,
    r20: number,
    r21: number,
    r22: number
) -> V
function robloxSerializers.cframe<V>(new: CFrameNew<V>): Serializer<V>
    return {
        serialize = function(value: V): unknown
            checkDatatype(value, "CFrame")
            local c = { (value :: any):GetComponents() } -- the cast of readField, for a method
            for position, component in c do
                if not isFinite(component) then
                    error(`a CFrame whose component {position} is not a finite number`, 0)
                end
            end
            for position, expected in IDENTITY do
                if c[3 + position] ~= expected then
                    return c
                end
            end
            return { c[1], c[2], c[3] }
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 3, 12 }, "a stored CFrame")
            local r = if #n == 3 then IDENTITY else { table.unpack(n, 4, 12) }
            return new(n[1], n[2], n[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
        end,
    }
end

-- Color3 as { r, g, b }, the channels as Roblox holds them.
function robloxSerializers.color3<V>(new: (r: number, g: number, b: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "Color3", { "R", "G", "B" })
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 3 }, "a stored Color3")
            return new(n[1], n[2], n[3])
        end,
    }
end

-- UDim as { scale, offset }, the offset whole.
function robloxSerializers.udim<V>(new: (scale: number, offset: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "UDim", { "Scale", "Offset" })
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 2 }, "a stored UDim")
            whole(n[2], "a stored UDim offset")
            return new(n[1], n[2])
        end,
    }
end

-- UDim2 as { xScale, xOffset, yScale, yOffset }, the offsets whole.
function robloxSerializers.udim2<V>(
    new: (xScale: number, xOffset: number, yScale: number, yOffset: number) -> V
): Serializer<V>
    return {
        serialize = function(value: V): unknown
            checkDatatype(value, "UDim2")
            local x = readNumbers(readField(value, "X"), "UDim", { "Scale", "Offset" })
            local y = readNumbers(readField(value, "Y"), "UDim", { "Scale", "Offset" })
            return { x[1], x[2], y[1], y[2] }
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 4 }, "a stored UDim2")
            whole(n[2], "a stored UDim2 offset")
            whole(n[4], "a stored UDim2 offset")
            return new(n[1], n[2], n[3], n[4])
        end,
    }
end

-- An item of one enum, by name: `robloxSerializers.enum(Enum.Material:GetEnumItems(), fallback)`. A
-- name the enum lost since the save decodes as `fallback` when given, and is refused otherwise.
function robloxSerializers.enum<V>(items: { V }, fallback: V?): Serializer<V>
    local byName: { [string]: V } = {}
    for _, item in items do
        local name = readField(item, "Name")
        if type(name) ~= "string" then
            error("an enum serializer takes the items of one enum, as GetEnumItems() returns them", 0)
        end
        byName[name] = item
    end
    return {
        serialize = function(value: V): unknown
            local name = readField(value, "Name")
            if type(name) ~= "string" or byName[name] ~= value then
                error(`expected an item of the enum, got {tostring(value)}`, 0)
            end
            return name
        end,
        deserialize = function(stored: unknown): V
            local item = if type(stored) == "string" then byName[stored] or fallback else nil
            if item == nil then
                error(`a stored enum item: {tostring(stored)} is not the name of an item of the enum`, 0)
            end
            return item
        end,
    }
end

-- DateTime as its Unix time in milliseconds: `robloxSerializers.dateTime(DateTime.fromUnixTimestampMillis)`.
function robloxSerializers.dateTime<V>(fromUnixTimestampMillis: (millis: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            local millis = readField(value, "UnixTimestampMillis")
            if type(millis) ~= "number" or not isFinite(millis) or millis % 1 ~= 0 then
                error(`expected a DateTime, got a {typeof(value)}`, 0)
            end
            return millis
        end,
        deserialize = function(stored: unknown): V
            if type(stored) ~= "number" or not isFinite(stored) or stored % 1 ~= 0 then
                error(`a stored DateTime: expected whole milliseconds, got {tostring(stored)}`, 0)
            end
            return fromUnixTimestampMillis(stored)
        end,
    }
end

-- NumberRange as { min, max }; a stored minimum above the maximum is refused.
function robloxSerializers.numberRange<V>(new: (min: number, max: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "NumberRange", { "Min", "Max" })
        end,
        deserialize = function(stored: unknown): V
            local n = storedNumbers(stored, { 2 }, "a stored NumberRange")
            if n[1] > n[2] then
                error("a stored NumberRange: the minimum is above the maximum", 0)
            end
            return new(n[1], n[2])
        end,
    }
end

-- BrickColor as its number; a number that names no BrickColor is refused (Roblox would quietly
-- give another color).
function robloxSerializers.brickColor<V>(new: (number: number) -> V): Serializer<V>
    return {
        serialize = function(value: V): unknown
            return readNumbers(value, "BrickColor", { "Number" })[1]
        end,
        deserialize = function(stored: unknown): V
            if type(stored) ~= "number" or stored % 1 ~= 0 then
                error(`a stored BrickColor: expected a whole number, got {tostring(stored)}`, 0)
            end
            local color = new(stored)
            if readField(color, "Number") ~= stored then
                error(`a stored BrickColor: {stored} is not the number of a BrickColor`, 0)
            end
            return color
        end,
    }
end

return table.freeze(robloxSerializers)
--- end
