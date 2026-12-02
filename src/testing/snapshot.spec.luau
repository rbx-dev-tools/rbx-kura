-- The snapshot test (S8, design 30.8): the files it writes, and an edited, removed or swapped
-- serializer entry, a removed step and a missing file in CI, each with its message.
local KuraTypes = require("../KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TestingTypes = require("./TestingTypes")
local asTable = require("../libraries/asTable")
local bytesSerializer = require("../modules/serializers/bytesSerializer")
local createMemoryFiles = require("../../bench/spec/createMemoryFiles")
local serde = require("@lune/serde")
local snapshot = require("./snapshot")

type Home = { spawn: { x: number, y: number } }

local json: TestingTypes.Json = {
    encode = function(value: unknown): string
        return serde.encode("json", value)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}

local function number(value: unknown): number
    return if type(value) == "number" then value else 0
end

local function spawnOf(stored: unknown, first: unknown, second: unknown): Home
    local fields = asTable(stored)
    if fields == nil then
        error("not a table", 0)
    end
    return { spawn = { x = number(fields[first]), y = number(fields[second]) } }
end

-- 1: the spawn as a map; 2: the spawn as an array.
local MAP: KuraTypes.AnySerializer = {
    serialize = function(home: Home): unknown
        return { x = home.spawn.x, y = home.spawn.y }
    end,
    deserialize = function(stored: unknown): Home
        return spawnOf(stored, "x", "y")
    end,
}
local ARRAY: KuraTypes.AnySerializer = {
    serialize = function(home: Home): unknown
        return { home.spawn.x, home.spawn.y }
    end,
    deserialize = function(stored: unknown): Home
        return spawnOf(stored, 1, 2)
    end,
}
-- Entry 2 edited: it swaps the two numbers in its encode.
local ARRAY_EDITED: KuraTypes.AnySerializer = {
    serialize = function(home: Home): unknown
        return { home.spawn.y, home.spawn.x }
    end,
    deserialize = ARRAY.deserialize,
}

local function homeGame(serializers: { KuraTypes.AnySerializer }, steps: number?): (store: KuraTypes.Store) -> ()
    return function(store)
        local migrations: { KuraTypes.Migration } = {}
        for _ = 1, steps or 0 do
            table.insert(migrations, {
                up = function(old: unknown): unknown
                    return old
                end,
            })
        end
        store.slice<<Home>>({
            key = "home",
            default = { spawn = { x = 0, y = 0 } },
            serializer = serializers,
            migrations = migrations,
        })
    end
end

local SAMPLES: { [string]: { unknown } } = { home = { { spawn = { x = 10, y = 5 } } } }

local function run(memory: TestingTypes.MemoryFiles, declare: (store: KuraTypes.Store) -> (), ci: boolean?)
    snapshot({
        declare = declare,
        folder = "snapshots",
        files = memory.files,
        json = json,
        samples = SAMPLES,
        writeMissing = ci ~= true,
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("the first run writes the newest entry and the newest version, the next passes", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP, ARRAY }, 1))
        expect.equal(memory.files.list("snapshots/home"), { "serializer2.json", "v1.json" })
        expect.equal(
            json.decode(memory.contents["snapshots/home/serializer2.json"]),
            { slice = "home", serializer = 2, stored = { { 0, 0 }, { 10, 5 } } }
        )
        local version: { [unknown]: unknown } = asTable(json.decode(memory.contents["snapshots/home/v1.json"])) or {}
        expect.equal({ version.version, version.serializer }, { 1, 2 })
        run(memory, homeGame({ MAP, ARRAY }, 1), true)
    end)

    spec.test("a new entry writes its file, and the old one stays and is checked", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP }))
        run(memory, homeGame({ MAP, ARRAY }))
        expect.equal(memory.files.list("snapshots/home"), { "serializer1.json", "serializer2.json", "v0.json" })
        expect.equal(json.decode(memory.contents["snapshots/home/serializer1.json"]), {
            slice = "home",
            serializer = 1,
            stored = { { x = 0, y = 0 }, { x = 10, y = 5 } },
        })
    end)

    spec.test("in CI a missing file fails instead of being written", function(expect)
        local memory = createMemoryFiles()
        local message = expect.fails(function()
            run(memory, homeGame({ MAP }), true)
        end)
        expect.truthy(
            string.find(message, "snapshots/home/serializer1.json is missing, and writeMissing is false", 1, true),
            message
        )
        expect.equal(memory.files.list("snapshots/home"), {})
    end)

    spec.test("an edited serialize fails, naming the entry, the sample and the difference", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP, ARRAY }))
        local message = expect.fails(function()
            run(memory, homeGame({ MAP, ARRAY_EDITED }))
        end)
        expect.truthy(
            string.find(
                message,
                "home entry 2 does not give back serializer2.json, sample 2, at [1]: 10 then 5",
                1,
                true
            ),
            message
        )
    end)

    spec.test("an edited deserialize fails", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP, ARRAY }))
        local edited: KuraTypes.AnySerializer = {
            serialize = ARRAY.serialize,
            deserialize = function(stored: unknown): Home
                return spawnOf(stored, 2, 1)
            end,
        }
        local message = expect.fails(function()
            run(memory, homeGame({ MAP, edited }))
        end)
        expect.truthy(
            string.find(message, "home entry 2 does not give back serializer2.json, sample 2", 1, true),
            message
        )
    end)

    spec.test("a removed entry fails", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP }))
        run(memory, homeGame({ MAP, ARRAY }))
        local message = expect.fails(function()
            run(memory, homeGame({ MAP }))
        end)
        expect.truthy(
            string.find(
                message,
                "home: serializer2.json exists but the list has 1 entries: an entry was removed",
                1,
                true
            ),
            message
        )
    end)

    spec.test("two entries swapped fail", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP }))
        run(memory, homeGame({ MAP, ARRAY }))
        local message = expect.fails(function()
            run(memory, homeGame({ ARRAY, MAP }))
        end)
        expect.truthy(
            string.find(
                message,
                "home entry 1 does not give back serializer1.json, sample 1, at [1]: nothing then 0",
                1,
                true
            ),
            message
        )
        expect.truthy(
            string.find(
                message,
                "home entry 2 does not give back serializer2.json, sample 2, at [1]: 10 then nothing",
                1,
                true
            ),
            message
        )
    end)

    spec.test("a sample that changed fails against the newest file", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP }))
        local message = expect.fails(function()
            snapshot({
                declare = homeGame({ MAP }),
                folder = "snapshots",
                files = memory.files,
                json = json,
                samples = { home = { { spawn = { x = 10, y = 6 } } } },
                writeMissing = true,
            })
        end)
        expect.truthy(
            string.find(
                message,
                "home entry 1 encodes sample 2 otherwise than serializer1.json keeps it, at y: 5 then 6",
                1,
                true
            ),
            message
        )
    end)

    spec.test("a removed step fails", function(expect)
        local memory = createMemoryFiles()
        run(memory, homeGame({ MAP }, 2))
        local message = expect.fails(function()
            run(memory, homeGame({ MAP }, 1))
        end)
        expect.truthy(
            string.find(message, "home: v2.json exists but the list has 1 steps: a step was removed", 1, true),
            message
        )
    end)

    spec.test("a buffer is kept in base64 and compared byte for byte", function(expect)
        local memory = createMemoryFiles()
        local function declare(store: KuraTypes.Store)
            store.slice({ key = "blob", default = "\0\1\2", serializer = bytesSerializer })
        end
        run(memory, declare)
        expect.equal(
            json.decode(memory.contents["snapshots/blob/serializer1.json"]),
            { slice = "blob", serializer = 1, stored = { { ["$buffer"] = "AAEC" } } }
        )
        run(memory, declare, true)
    end)
end
