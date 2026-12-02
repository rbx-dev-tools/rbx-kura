-- checkMigrations (S9, design 30.8): the replay of every kept sample through the current build, a
-- rename through a retired slice, and each failure with the file and the sample it names.
local PlayerDataTypes = require("../PlayerDataTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TestingTypes = require("./TestingTypes")
local asTable = require("../libraries/asTable")
local checkMigrations = require("./checkMigrations")
local createMemoryFiles = require("../../bench/spec/createMemoryFiles")
local serde = require("@lune/serde")
local snapshot = require("./snapshot")

type Declare = (playerData: PlayerDataTypes.PlayerData) -> ()

local json: TestingTypes.Json = {
    encode = function(value: unknown): string
        return serde.encode("json", value)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}

local function fieldOf(value: unknown, name: string): unknown
    local fields = asTable(value)
    return if fields ~= nil then fields[name] else nil
end

local function coinsOf(value: unknown): number
    local coins = fieldOf(value, "coins")
    return if type(coins) == "number" then coins else 0
end

-- Build 1: the coins are a number. Build 2 adds a step that makes them a table.
local function coinsGame(step: ((old: unknown) -> unknown)?, validate: ((value: unknown) -> boolean)?): Declare
    return function(playerData)
        if step == nil then
            playerData.slice({ key = "coins", default = 0 })
        else
            playerData.slice({
                key = "coins",
                default = { coins = 0 },
                migrations = { { up = step } },
                validate = validate,
            })
        end
    end
end

local function toTable(old: unknown): unknown
    return { coins = old }
end

local function both(memory: TestingTypes.MemoryFiles, declare: Declare, samples: { [string]: { unknown } }?)
    snapshot({
        declare = declare,
        folder = "snapshots",
        files = memory.files,
        json = json,
        samples = samples,
        writeMissing = true,
    })
    checkMigrations({ declare = declare, folder = "snapshots", files = memory.files, json = json })
end

return function(spec: SpecTypes.Spec)
    spec.test("each kept version loads in the newest build", function(expect)
        local memory = createMemoryFiles()
        both(memory, coinsGame(), { coins = { 120 } })
        both(memory, coinsGame(toTable), { coins = { { coins = 120 } } })
        expect.equal(memory.files.list("snapshots/coins"), { "v0.json", "v1.json" })
    end)

    spec.test("a step that raises on a past sample fails, naming the file and the sample", function(expect)
        local memory = createMemoryFiles()
        both(memory, coinsGame(), { coins = { 120 } })
        local message = expect.fails(function()
            both(
                memory,
                coinsGame(function(old: unknown): unknown
                    if old == 120 then
                        error("no such coins")
                    end
                    return { coins = old }
                end)
            )
        end)
        expect.truthy(
            string.find(message, "snapshots/coins/v0.json, sample 2: the load is refused (MigrationFailed)", 1, true),
            message
        )
    end)

    spec.test("a result the validator refuses fails", function(expect)
        local memory = createMemoryFiles()
        both(memory, coinsGame(), { coins = { -5 } })
        local message = expect.fails(function()
            both(
                memory,
                coinsGame(toTable, function(value: unknown): boolean
                    return coinsOf(value) >= 0
                end)
            )
        end)
        expect.truthy(
            string.find(message, "snapshots/coins/v0.json, sample 2: the load is refused (MigrationFailed)", 1, true),
            message
        )
        expect.truthy(string.find(message, "the slice's validator refuses what it produced", 1, true), message)
    end)

    spec.test("a result that does not survive a save and a load fails", function(expect)
        local memory = createMemoryFiles()
        both(memory, coinsGame(), { coins = { 1.25 } })
        -- The newest codec keeps whole coins only.
        local whole: PlayerDataTypes.AnyCodec = {
            encode = function(value: unknown): unknown
                return math.floor(coinsOf(value))
            end,
            decode = function(stored: unknown): unknown
                return { coins = stored }
            end,
        }
        local message = expect.fails(function()
            both(memory, function(playerData)
                playerData.slice({
                    key = "coins",
                    default = { coins = 0 },
                    codec = { whole },
                    migrations = { { up = toTable } },
                })
            end)
        end)
        expect.truthy(
            string.find(
                message,
                "snapshots/coins/v0.json, sample 2: slice coins does not survive a save and a load, at coins: 1.25 then 1",
                1,
                true
            ),
            message
        )
    end)

    spec.test("a rename through a retired slice replays the old samples", function(expect)
        local memory = createMemoryFiles()
        both(memory, function(playerData)
            playerData.slice({ key = "pets", default = { "cat" } })
        end, { pets = { { "dog", "fox" } } })
        both(memory, function(playerData)
            playerData.retiredSlice({ key = "pets" })
            playerData.slice({
                key = "companions",
                default = {},
                migrations = {
                    {
                        reads = { pets = "retired" },
                        move = function(_: unknown, sources: { [string]: unknown }): unknown
                            return sources.pets or {}
                        end,
                    },
                },
            })
        end)
        local companions: { [unknown]: unknown } = asTable(json.decode(memory.contents["snapshots/companions/v1.json"]))
            or {}
        expect.equal(companions.others, { pets = { version = 1, codec = 0 } })
    end)

    spec.test("a move added after its source passed the label fails with both files", function(expect)
        local memory = createMemoryFiles()
        local steps: { PlayerDataTypes.Migration } = {
            { label = "coinsRenamed", up = toTable },
            {
                up = function(_: unknown): unknown
                    return { gold = 0 }
                end,
            },
        }
        local function inventory(playerData: PlayerDataTypes.PlayerData)
            playerData.slice({ key = "inventory", default = { gold = 0 }, migrations = steps })
        end
        both(memory, function(playerData)
            inventory(playerData)
            playerData.slice({ key = "wallet", default = { coins = 0 } })
        end)
        local message = expect.fails(function()
            both(memory, function(playerData)
                inventory(playerData)
                playerData.slice({
                    key = "wallet",
                    default = { coins = 0 },
                    migrations = {
                        {
                            reads = { inventory = "coinsRenamed" },
                            move = function(old: unknown, sources: { [string]: unknown }): unknown
                                return { coins = coinsOf(old) + coinsOf(sources.inventory) }
                            end,
                        },
                    },
                })
            end)
        end)
        expect.truthy(
            string.find(
                message,
                'snapshots/wallet/v0.json: slice "wallet" step 1 reads inventory after its step 1, and this file was written with inventory at step 2 (snapshots/inventory/v2.json)',
                1,
                true
            ),
            message
        )
    end)

    spec.test("a new player whose studio value does not survive a save and a load fails", function(expect)
        local whole: PlayerDataTypes.AnyCodec = {
            encode = function(value: unknown): unknown
                return math.floor(coinsOf(value))
            end,
            decode = function(stored: unknown): unknown
                return { coins = stored }
            end,
        }
        local message = expect.fails(function()
            checkMigrations({
                declare = function(playerData: PlayerDataTypes.PlayerData)
                    playerData.slice({ key = "coins", default = { coins = 0 }, studio = { coins = 2.5 }, codec = whole })
                end,
                folder = "snapshots",
                files = createMemoryFiles().files,
                json = json,
            })
        end)
        expect.truthy(
            string.find(message, "a new player record with the studio values: slice coins does not survive", 1, true),
            message
        )
        expect.equal(string.find(message, "a new player record:", 1, true), nil)
    end)

    spec.test("the slices of a slot are loaded as a slot record", function(expect)
        local memory = createMemoryFiles()
        both(memory, function(playerData)
            playerData.slice({ key = "build", kind = "slot", default = { blocks = 0 } })
            playerData.slice({ key = "coins", default = 0 })
        end)
        local build: { [unknown]: unknown } = asTable(json.decode(memory.contents["snapshots/build/v0.json"])) or {}
        expect.equal(build.others, {})
    end)

    spec.test("each sample is written back in the previous pair and comes back the same (S3)", function(expect)
        local memory = createMemoryFiles()
        local function withDown(down: (new: unknown) -> unknown): Declare
            return function(playerData)
                playerData.slice({
                    key = "coins",
                    default = { coins = 0 },
                    migrations = { { up = toTable, down = down } },
                })
            end
        end
        both(memory, coinsGame(), { coins = { 120 } })
        both(
            memory,
            withDown(function(new: unknown): unknown
                return coinsOf(new)
            end),
            { coins = { { coins = 120 } } }
        )
        local message = expect.fails(function()
            both(
                memory,
                withDown(function(): unknown
                    return 0
                end)
            )
        end)
        expect.truthy(
            string.find(
                message,
                "snapshots/coins/v0.json, sample 2: slice coins does not come back from codec 0 version 0",
                1,
                true
            ),
            message
        )
    end)

    spec.test("with the A21 options on, an old field the build dropped without a migration fails", function(expect)
        local memory = createMemoryFiles()
        both(memory, function(playerData)
            playerData.slice({ key = "settings", default = { volume = 1, mute = false } })
        end, { settings = { { volume = 1, mute = false } } })
        -- Build 2 drops `mute` from the default, with a step that forgets to drop it from the data.
        local function second(refuse: boolean?): Declare
            return function(playerData)
                playerData.slice({
                    key = "settings",
                    default = { volume = 1 },
                    migrations = {
                        {
                            up = function(old: unknown): unknown
                                return old
                            end,
                        },
                    },
                    unknownFields = if refuse then "refuse" else nil,
                })
            end
        end
        snapshot({
            declare = second(),
            folder = "snapshots",
            files = memory.files,
            json = json,
            samples = { settings = { { volume = 1 } } },
            writeMissing = true,
        })
        local function check(fields: "keep" | "refuse"?)
            checkMigrations({
                declare = second(),
                folder = "snapshots",
                files = memory.files,
                json = json,
                unknownFields = fields,
            })
        end
        check()
        check("keep")
        local message = expect.fails(function()
            check("refuse")
        end)
        expect.truthy(
            string.find(
                message,
                'snapshots/settings/v0.json, sample 1: the load is refused (UnknownKeys): slice "settings" holds the field "mute"',
                1,
                true
            ),
            message
        )
        local own = expect.fails(function()
            checkMigrations({
                declare = second(true),
                folder = "snapshots",
                files = memory.files,
                json = json,
            })
        end)
        expect.truthy(string.find(own, 'holds the field "mute"', 1, true), "the slice's own option works too")
    end)
end
