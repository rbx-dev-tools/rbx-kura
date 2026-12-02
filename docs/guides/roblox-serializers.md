# Serializers for Roblox types

A DataStore keeps JSON: numbers, strings, booleans and tables of them. A `Vector3`, a `CFrame` or an
`Enum` item cannot be written as it is, so a slice that holds one declares a **serializer**, two pure
functions that turn the value into a form a DataStore keeps and back
([order of execution](../concepts/order-of-execution.md#what-is-saved-serialization)).

The library ships the mechanism, not the formats: the `serializer` field of a slice, the combinators
`serializers.record`, `serializers.array` and `serializers.map`, `serializers.bytes` for binary data and the opt-in
`serializers.compact`. It ships **no serializer of a Roblox type**. A stored format the library shipped would
bind every game that used it for as long as its records live, and a fix or an improvement of it
would change the bytes of every one of those games at once. Instead, this page holds code you copy
into your game: from then on the format is yours, and only you change it, by appending an entry.

## The module to copy

Save it as a ModuleScript of your game, `robloxSerializers`. Each builder takes the constructor of its
type (`robloxSerializers.vector3(Vector3.new)`), so the same file runs in your Lune specs, where the
types come from `@lune/roblox`.

<!-- example: serializers/robloxSerializers -->
```luau
-- robloxSerializers.luau: serializers for ten Roblox datatypes, copied from the Kura docs. Once
-- an entry of a slice's serializer list uses one of them, its stored form must never change: edit a
-- copy under a new name instead, and append a new entry.
local Kura = require(path.to.Kura)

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
```

| Type | Builder | Stored as |
|---|---|---|
| Vector2 | `robloxSerializers.vector2(Vector2.new)` | `{ x, y }` |
| Vector3 | `robloxSerializers.vector3(Vector3.new)` | `{ x, y, z }` |
| CFrame | `robloxSerializers.cframe(CFrame.new)` | `{ x, y, z }` with no rotation, else its 12 components |
| Color3 | `robloxSerializers.color3(Color3.new)` | `{ r, g, b }` |
| UDim | `robloxSerializers.udim(UDim.new)` | `{ scale, offset }` |
| UDim2 | `robloxSerializers.udim2(UDim2.new)` | `{ xScale, xOffset, yScale, yOffset }` |
| EnumItem | `robloxSerializers.enum(Enum.Material:GetEnumItems(), fallback?)` | its name |
| DateTime | `robloxSerializers.dateTime(DateTime.fromUnixTimestampMillis)` | Unix time in milliseconds |
| NumberRange | `robloxSerializers.numberRange(NumberRange.new)` | `{ min, max }` |
| BrickColor | `robloxSerializers.brickColor(BrickColor.new)` | its number |

Every decoder raises on a malformed stored value, and the library turns that into a load refused
as `Corrupt`: a player's data is never replaced by the default. An enum item is stored by name, so
a change of its number in a later engine version does not move it. An item Roblox removes or
renames no longer decodes: give `enum` a `fallback` (one of the items) for an enum whose items come
and go, such as materials or fonts, and the name decodes as the fallback; leave it out where a
wrong item would be worse than a refused load.

## A slice that uses them

A serializer is a list: the position of an entry is its version, a load decodes each slice with the
entry that wrote it, and a save writes with the last one. **An entry that wrote data is never
edited.** Build each entry from a shape written next to it, never from the slice's current default:
an entry built from the default would change when the default does. Annotate each entry
`Kura.AnySerializer`, which the old type solver needs for a list of entries of different shapes.

<!-- example: serializers/homeSerializers -->
```luau
-- homeSerializers.luau. Append only: an entry that wrote data is never changed.
local Kura = require(path.to.Kura)
local robloxSerializers = require(path.to.robloxSerializers)

local serializers = Kura.serializers

-- 1: the spawn and the wall color. The shape is written here, once: an entry built from the
-- slice's current default would change with it.
local v1: Kura.AnySerializer = serializers.record({ spawn = Vector3.zero, wall = Color3.new() }, {
    spawn = robloxSerializers.vector3(Vector3.new),
    wall = robloxSerializers.color3(Color3.new),
})

-- 2, appended when lamps joined the home: a record entry 1 wrote still decodes with entry 1, and
-- the slice's migration step adds the lamps.
local v2: Kura.AnySerializer = serializers.record({ spawn = Vector3.zero, wall = Color3.new(), lamps = {} }, {
    spawn = robloxSerializers.vector3(Vector3.new),
    wall = robloxSerializers.color3(Color3.new),
    lamps = serializers.array(robloxSerializers.vector3(Vector3.new)),
})

return { v1, v2 }
```

The slice names its type at the call, since the entries are `AnySerializer`:
`store.slice<<Home>>({ key = "home", default = DEFAULT_HOME, serializer = require(script.homeSerializers), migrations = ... })`.
A record written by entry 1 decodes with entry 1, its migration step adds the lamps, and its next
save writes it with entry 2.

## An outside serializer

A serializer library that turns a value into a buffer (or a string) plugs in as one entry: encode
calls it, decode checks the stored form and calls it back. The data store keeps a buffer as
`JSONEncode` writes one, compressed when that pays ([values](../values.md#1-buffers)).

<!-- example: serializers/outsideSerializer -->
```luau
local Kura = require(path.to.Kura)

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
```

The serializer's format is now part of your stored data. Pin its version: an upgrade that writes
other bytes for the same value is an edit of the entry. Append a new entry that uses the new version
instead, and keep the old one, with the old version of the serializer, for the records it wrote.

## Keeping the formats fixed

The snapshot test of the testing entry keeps the stored form of each entry of each slice in your
repository and fails when an entry no longer gives it back: an edited, removed or reordered entry,
or a serializer upgraded under an old entry. Wire it in your specs and CI as
[Studio and testing](studio-and-testing.md#snapshots-and-past-records) shows.
