-- The serializer list of the Serializers for Roblox types page, on a slice: a record entry 1 wrote decodes
-- with entry 1 and saves with entry 2, and the snapshot test and checkMigrations pass on it.
local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local createMemoryFiles = require("../../../spec/createMemoryFiles")
local homeSerializers = require("./homeSerializers")
local serde = require("@lune/serde")

local r = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local json: Testing.Json = {
    encode = function(value: unknown): string
        return serde.encode("json", value)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}

local function declare(store: Kura.Store, serializers: { Kura.AnySerializer }, steps: number)
    local migrations: { Kura.Migration } = {
        {
            up = function(old: unknown): unknown
                local home: { [unknown]: unknown } = table.clone(asTable(old) or {})
                home.lamps = {}
                return home
            end,
        },
    }
    store.slice({
        key = "home",
        default = { spawn = r.Vector3.new(0, 5, 0), wall = r.Color3.new(1, 1, 1), lamps = {} },
        serializer = serializers,
        migrations = table.move(migrations, 1, steps, 1, {}),
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("entry 1 decodes what it wrote, and entry 2 writes the lamps", function(expect)
        local v1, v2 = homeSerializers[1], homeSerializers[2]
        local stored = v1.serialize({ spawn = r.Vector3.new(1, 2, 3), wall = r.Color3.new(1, 0, 0) })
        expect.equal(stored, { spawn = { 1, 2, 3 }, wall = { 1, 0, 0 } })
        local home = v1.deserialize(stored)
        home.lamps = { r.Vector3.new(4, 5, 6) }
        expect.equal(v2.serialize(home), { spawn = { 1, 2, 3 }, wall = { 1, 0, 0 }, lamps = { { 4, 5, 6 } } })
    end)

    spec.test("the snapshot test and checkMigrations pass on the slice, build after build", function(expect)
        local memory = createMemoryFiles()
        local builds = {
            function(store: Kura.Store)
                declare(store, { homeSerializers[1] }, 0)
            end,
            function(store: Kura.Store)
                declare(store, homeSerializers, 1)
            end,
        }
        for _, build in builds do
            Testing.snapshot({
                declare = build,
                folder = "snapshots",
                files = memory.files,
                json = json,
                writeMissing = true,
            })
            Testing.checkMigrations({ declare = build, folder = "snapshots", files = memory.files, json = json })
        end
        expect.equal(
            memory.files.list("snapshots/home"),
            { "serializer1.json", "serializer2.json", "v0.json", "v1.json" }
        )
    end)
end
