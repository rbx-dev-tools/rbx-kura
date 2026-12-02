-- Refusing unknown slices at load (requirement A21, design 29.6): the refusal with its key, a moved
-- slice that is not unknown, `keep`, and a refusal that writes nothing.
local ControlTypes = require("../control/ControlTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local declareRetired = require("./declareRetired")
local declareSlice = require("./declareSlice")
local findUnknownKeys = require("./findUnknownKeys")
local prepareLoad = require("./prepareLoad")
local readRecord = require("../record/readRecord")

local USER_ID = 1234567890

local function recordWith(data: { [string]: unknown }): RecordTypes.Record
    return { format = 2, data = data, meta = { owner = { epoch = 1, renewCount = 0 } }, zones = {} }
end

-- A build with a record, a map and a list, with the option as given.
local function registry(slices: ControlTypes.UnknownKeys): SliceTypes.Registry
    local built: SliceTypes.Registry = { slices = {}, order = {}, unknownSlices = slices }
    declareSlice(built, { key = "settings", default = { audio = { music = true, volume = 1 }, name = "" } })
    declareSlice(built, { key = "pets", default = {} })
    declareSlice(built, { key = "tags", default = { "" } })
    return built
end

local function load(built: SliceTypes.Registry, data: { [string]: unknown }): SliceTypes.Prepared
    return prepareLoad(built, recordWith(data), false)
end

return function(spec: SpecTypes.Spec)
    spec.test("an unknown slice refuses the load with its key, and keep loads it", function(expect)
        local data: { [string]: unknown } =
            { settings = { audio = { music = true, volume = 1 }, name = "a" }, gems = { n = 3 } }
        local prepared = load(registry("refuse"), data)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "UnknownKeys")
        expect.equal(prepared.detail, 'the record holds the slice "gems", which this build does not declare')
        expect.equal(findUnknownKeys(recordWith(data), registry("refuse"), nil), { slice = "gems" })
        expect.equal(load(registry("keep"), data).ok, true, "keep is today's behaviour")
    end)

    spec.test("a field the default lacks is not searched, whatever the option", function(expect)
        local data: { [string]: unknown } = {
            settings = { audio = { music = true, volume = 1, mute = false }, name = "", x = 1 },
            pets = { rex = { age = 2 } },
            tags = { "a", "b" },
        }
        expect.equal(load(registry("refuse"), data).ok, true)
    end)

    spec.test("a slice renamed by a move is not unknown", function(expect)
        local built: SliceTypes.Registry = { slices = {}, order = {}, unknownSlices = "refuse" }
        declareRetired(built, { key = "gold" }, nil)
        declareSlice(built, {
            key = "coins",
            default = { balance = 0 },
            migrations = {
                {
                    reads = { gold = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        local gold = sources.gold
                        return { balance = if type(gold) == "number" then gold else 0 }
                    end,
                },
            },
        })
        local prepared = load(built, { gold = 7 })
        expect.equal(prepared.ok, true)
        expect.equal(prepared.data.coins, { balance = 7 })
    end)

    spec.test("a field the fill adds, and a slice the record lacks, are not unknown", function(expect)
        local built = registry("refuse")
        expect.equal(load(built, { settings = { audio = { music = true } } }).ok, true, "filled from the default")
        expect.equal(load(built, {}).ok, true)
    end)

    spec.test("a refused load writes nothing, and keep loads the record and saves its keys", function(expect)
        local world = createMemoryWorld()
        local function build(jobId: string, unknownSlices: ControlTypes.UnknownKeys?, withExtras: boolean)
            local playerData = createPlayerData({
                services = world.server(jobId),
                game = "spec",
                dataVersion = 1,
                environment = "test",
                unknownSlices = unknownSlices,
            })
            local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
            if withExtras then
                playerData.slice({ key = "extras", default = { n = 1 } })
            end
            return playerData, coins
        end
        local older = build("job-a", nil, true)
        local first = older.loadAsync(USER_ID)
        expect.truthy(first.ok, "the build that declares the slice loads")
        if first.ok then
            expect.truthy(older.releaseAsync(first.value) == "Saved", "and releases")
        end
        local name = older.nameOf(USER_ID)
        local before = world.stored(name.store, name.key)

        local refusing = build("job-b", "refuse", false)
        local result = refusing.loadAsync(USER_ID)
        expect.equal(result.ok, false)
        expect.equal(if result.ok then "Loaded" else result.reason, "UnknownKeys")
        expect.equal(world.stored(name.store, name.key), before, "nothing written, not even a release")

        local keeping, coins = build("job-c", nil, false)
        local loaded = keeping.loadAsync(USER_ID)
        expect.truthy(loaded.ok, "keep loads the same record")
        coins.update(USER_ID, function(data: { balance: number })
            return { balance = data.balance + 1 }
        end)
        if loaded.ok then
            expect.truthy(keeping.releaseAsync(loaded.value) == "Saved")
        end
        local record = readRecord(world.stored(name.store, name.key))
        expect.truthy(record ~= nil and record.data.extras ~= nil, "the unknown slice is kept through the save")
    end)
end
