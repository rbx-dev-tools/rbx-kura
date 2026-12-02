# Saving Roblox types (serializers)

A data store keeps JSON: numbers, strings, booleans and tables of them. A `Vector3`, a `CFrame`, a `Color3`, an `EnumItem` or an Instance cannot be written as they are. This page shows what happens if you try, the two ways to save such a value, and how to change the stored form later. The [slices and operations](../concepts/operations.md) page comes first.

## What you see if you try

<!-- example: serializers/refusedSpawn -->
```luau
-- A Vector3 straight in the default: refused when the slice is declared.
local spawn = store.slice({ key = "spawn", default = { position = Vector3.new(0, 5, 0) } })
```

```text
a default of slice "spawn" is refused (Invalid): slice "spawn": a Vector3 at position cannot be stored.
Keep numbers ({ x = 1, y = 2, z = 3 }), or give the slice serializer = { serialize = function(value) ... end,
deserialize = function(stored) ... end }
```

The same message comes back as the `detail` of an `update` or an operation that puts a Roblox value in a slice (`reason = "Invalid"`), at the change, not at the save. For an Instance it says to save its name or an id instead: an Instance is never saved, only what lets you build it again. There are two ways out.

## Option 1: keep plain numbers

The simplest: the slice holds numbers, and your game turns them into a `Vector3` and back.

<!-- example: serializers/plainSpawn -->
```luau
local spawn = store.slice({ key = "spawn", default = { x = 0, y = 5, z = 0 } })

-- Saving: the Vector3 becomes three numbers.
local function setSpawn(position: Vector3)
    spawn.update(player.UserId, function()
        return { x = position.X, y = position.Y, z = position.Z }
    end)
end

-- Loading: the three numbers become a Vector3 again.
local function getSpawn(): Vector3?
    local saved = store.read(player.UserId, spawn)
    return if saved then Vector3.new(saved.x, saved.y, saved.z) else nil
end

setSpawn(Vector3.new(10, 5, 2))
local back = getSpawn() -- the Vector3 10, 5, 2
```

**Stored**:

```json
{ "data": { "spawn": { "x": 10, "y": 5, "z": 2 } } }
```

## Option 2: a serializer

When the rest of your code should see a real `Vector3` in the slice, give the slice a **serializer**: two functions the library calls for you, one at each save and one at each load.

<!-- example: serializers/spawnSerializer -->
```luau
type Spawn = { position: Vector3 }

local spawn = store.slice<<Spawn>>({
    key = "spawn",
    default = { position = Vector3.new(0, 5, 0) },
    serializer = {
        -- At each save: what the game holds becomes what the data store keeps.
        serialize = function(value: Spawn): unknown
            local p = value.position
            return { x = p.X, y = p.Y, z = p.Z }
        end,
        -- At each load: what the data store kept becomes what the game holds.
        deserialize = function(stored: unknown): Spawn
            local p = stored :: { x: number, y: number, z: number } -- what serialize wrote
            assert(type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number", "a damaged spawn")
            return { position = Vector3.new(p.x, p.y, p.z) }
        end,
    },
})
```

=== "In the game"

    ```text
    store.read(player.UserId, spawn)  -->  { position = Vector3.new(10, 5, 2) }
    ```

=== "Stored"

    ```json
    { "data": { "spawn": { "x": 10, "y": 5, "z": 2 } }, "meta": { "serializers": { "spawn": 1 } } }
    ```

`meta.serializers` records which serializer wrote each slice (here the first and only one). Like `run`, both functions never wait and read only what they are given. A `deserialize` that raises refuses the load (`Corrupt`): a damaged record is never replaced by the default.

## When the stored form changes: a list

A serializer that wrote data is never edited: the records it wrote must still load. To store the slice another way, give `serializer` a list, the old entry first and the new one last. The position of an entry is its version.

<!-- example: serializers/spawnVersions -->
```luau
type Spawn = { position: Vector3 }

-- 1: the first format, as it wrote data. Never edited again.
local asMap: Kura.AnySerializer = {
    serialize = function(value: Spawn): unknown
        local p = value.position
        return { x = p.X, y = p.Y, z = p.Z }
    end,
    deserialize = function(stored: unknown): Spawn
        local p = stored :: { x: number, y: number, z: number }
        return { position = Vector3.new(p.x, p.y, p.z) }
    end,
}

-- 2: the new format, appended: an array is shorter.
local asArray: Kura.AnySerializer = {
    serialize = function(value: Spawn): unknown
        local p = value.position
        return { p.X, p.Y, p.Z }
    end,
    deserialize = function(stored: unknown): Spawn
        local p = stored :: { number }
        return { position = Vector3.new(p[1], p[2], p[3]) }
    end,
}

local spawn = store.slice<<Spawn>>({
    key = "spawn",
    default = { position = Vector3.new(0, 5, 0) },
    serializer = { asMap, asArray },
})
```

=== "Stored by the old build"

    ```json
    { "data": { "spawn": { "x": 10, "y": 5, "z": 2 } }, "meta": { "serializers": { "spawn": 1 } } }
    ```

=== "After the next save of the new build"

    ```json
    { "data": { "spawn": [10, 5, 2] }, "meta": { "serializers": { "spawn": 2 } } }
    ```

A load reads each slice with the entry that wrote it; a save writes with the last one. Annotate each entry `Kura.AnySerializer` and name the slice's type at the call (`store.slice<<Spawn>>`), which the old type solver needs for a list. A record written by a newer build than the server's list is refused with `NewerData` before anything is written ([Deploying a format change](deploying-a-format-change.md)). The snapshot test of your specs fails when an entry that wrote data is edited, removed or reordered ([Testing your steps](migrations.md#testing-your-steps)). A change of the data's shape (a field renamed) is a [migration](migrations.md), not a serializer.

## Several fields: the combinators

`Kura.serializers` builds the serializer of a table from the serializers of its fields: `record` sends the fields you name through theirs and keeps the others as they are, `array` applies one to every item of a list, and `map` to every value of a table with string keys.

<!-- example: serializers/homeRecord -->
```luau
local serializers = Kura.serializers

-- One Vector3, written once and used for every field that holds one.
local vector3: Kura.Serializer<Vector3> = {
    serialize = function(value: Vector3): unknown
        return { value.X, value.Y, value.Z }
    end,
    deserialize = function(stored: unknown): Vector3
        local p = stored :: { number }
        return Vector3.new(p[1], p[2], p[3])
    end,
}

local DEFAULT_HOME = { name = "Home", spawn = Vector3.new(0, 5, 0), lamps = {} :: { Vector3 } }

local home = store.slice({
    key = "home",
    default = DEFAULT_HOME,
    serializer = serializers.record(DEFAULT_HOME, {
        spawn = vector3, -- one Vector3
        lamps = serializers.array(vector3), -- a list of them
        -- `name` is a string: stored as it is
    }),
})
```

**Stored**, with one lamp:

```json
{ "data": { "home": { "name": "Home", "spawn": [0, 5, 0], "lamps": [[1, 2, 3]] } } }
```

## Binary data and outside formats

A string of any bytes (a picture, a packed level) is stored as a buffer with `serializers.bytes`; the game keeps an ordinary string:

<!-- example: serializers/bytesField -->
```luau
local DEFAULT_PLOT = { name = "My plot", thumbnail = "" } -- `thumbnail`: any bytes, in a string

local plot = store.slice({
    key = "plot",
    default = DEFAULT_PLOT,
    serializer = Kura.serializers.record(DEFAULT_PLOT, { thumbnail = Kura.serializers.bytes }),
})
```

A serializer library that turns a value into a buffer plugs in as one entry, which checks the stored form and calls the library back:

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

Its format is now part of your stored data: pin its version, and when an upgrade writes other bytes, append a new entry that uses it and keep the old one for the records it wrote.

## Making a big slice smaller

`serializers.compact` packs a slice into one buffer (each key written once, small numbers in one byte), which Roblox also compresses when that is shorter. The game still reads and changes a plain table.

<!-- example: serializers/compactInventory -->
```luau
local serializers = Kura.serializers
local DEFAULT_INVENTORY = { items = {} :: { string } }

local inventory = store.slice({
    key = "inventory",
    default = DEFAULT_INVENTORY,
    serializer = serializers.compact(serializers.plain(DEFAULT_INVENTORY)),
})
```

| Measured on game-like profiles | Plain JSON | Packed and compressed |
|---|---:|---:|
| new player, 5 items | 1 092 bytes | 704 bytes (64 %) |
| regular, 150 items | 18 231 bytes | 4 648 bytes (25 %) |
| veteran, 1 500 items | 178 462 bytes | 35 212 bytes (20 %) |

Plain JSON stays the default, because any tool can read it. Turn `compact` on for a slice that grows toward its size limit; a slice can switch to it at any time with no migration, since it still reads the plain form saved before. For a slice with a record serializer, pack that one: `serializers.compact(homeSerializer)`.

## Why Kura ships no Roblox format

A format the library shipped would be in the saved data of every game that used it, for as long as those records live: fixing or improving it would change the stored bytes of all those games at once. Your own serializer, or plain numbers, is a format only you change, by appending an entry. [Values, buffers and serializers](../values.md) has the measurements behind these choices.
