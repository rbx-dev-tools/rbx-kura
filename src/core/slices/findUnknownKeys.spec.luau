-- Refusing unknown slices and fields at load (requirement A21, design 29.6): each refusal with its
-- path, the places a field is not searched, a moved slice that is not unknown, `keep`, and a
-- refusal that writes nothing.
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

-- A build with a record, a map and a list, with the two options as given.
local function registry(slices: ControlTypes.UnknownKeys, fields: ControlTypes.UnknownKeys): SliceTypes.Registry
    local built: SliceTypes.Registry = { slices = {}, order = {}, unknownSlices = slices }
    declareSlice(built, {
        key = "settings",
        default = { audio = { music = true, volume = 1 }, name = "" },
        unknownFields = fields,
    })
    declareSlice(built, { key = "pets", default = {}, unknownFields = fields })
    declareSlice(built, { key = "tags", default = { "" }, unknownFields = fields })
    return built
end

local function load(built: SliceTypes.Registry, data: { [string]: unknown }): SliceTypes.Prepared
    return prepareLoad(built, recordWith(data), false)
end

return function(spec: SpecTypes.Spec)
    spec.test("an unknown slice refuses the load with its key, and keep loads it", function(expect)
        local data: { [string]: unknown } =
            { settings = { audio = { music = true, volume = 1 }, name = "a" }, gems = { n = 3 } }
        local prepared = load(registry("refuse", "keep"), data)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "UnknownKeys")
        expect.equal(prepared.detail, 'the record holds the slice "gems", which this build does not declare')
        local found = findUnknownKeys(recordWith(data), registry("refuse", "keep"), { kind = nil, values = {} })
        expect.equal(found, { slice = "gems", path = "" })
        expect.equal(load(registry("keep", "keep"), data).ok, true, "keep is today's behaviour")
    end)

    spec.test("an unknown nested field refuses the load with its slice and its path", function(expect)
        local data: { [string]: unknown } =
            { settings = { audio = { music = true, volume = 1, mute = false }, name = "a" } }
        local prepared = load(registry("keep", "refuse"), data)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "UnknownKeys")
        expect.equal(
            prepared.detail,
            'slice "settings" holds the field "audio.mute", which this build does not declare'
        )
        local top =
            load(registry("keep", "refuse"), { settings = { audio = { music = true, volume = 1 }, name = "", x = 1 } })
        expect.equal(top.detail, 'slice "settings" holds the field "x", which this build does not declare')
        expect.equal(load(registry("keep", "keep"), data).ok, true)
    end)

    spec.test("a map, a list and a slice with its own validator are not searched", function(expect)
        local data: { [string]: unknown } = {
            pets = { rex = { age = 2 }, fido = { age = 3, extra = true } },
            tags = { "a", "b" },
            settings = { audio = { music = true, volume = 1 }, name = "" },
        }
        expect.equal(load(registry("refuse", "refuse"), data).ok, true)
        local own: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(own, {
            key = "bag",
            default = { size = 1 },
            validate = function(value: unknown): boolean
                return type(value) == "table"
            end,
            unknownFields = "refuse",
        })
        expect.equal(load(own, { bag = { size = 2, more = 1 } }).ok, true)
    end)

    spec.test("a slice renamed by a move is not unknown", function(expect)
        local built: SliceTypes.Registry = { slices = {}, order = {}, unknownSlices = "refuse" }
        declareRetired(built, { key = "gold" }, nil)
        declareSlice(built, {
            key = "coins",
            default = { balance = 0 },
            unknownFields = "refuse",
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
        local built = registry("refuse", "refuse")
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

    -- A typed slice with `lastDaily: number?` and a nested `pet.nickname`, which the default leaves out.
    local function optionalRegistry(names: { string }?): SliceTypes.Registry
        local built: SliceTypes.Registry = { slices = {}, order = {}, unknownSlices = "keep" }
        declareSlice(built, {
            key = "coins",
            default = { balance = 0, pet = { name = "" } },
            unknownFields = "refuse",
            optional = names,
        })
        return built
    end

    spec.test("an optional field the slice lists loads, and the same field unlisted refuses", function(expect)
        local data: { [string]: unknown } = { coins = { balance = 3, lastDaily = 7, pet = { name = "a" } } }
        expect.equal(load(optionalRegistry({ "lastDaily" }), data).ok, true)
        local refused = load(optionalRegistry(nil), data)
        expect.equal(refused.ok, false)
        expect.equal(refused.detail, 'slice "coins" holds the field "lastDaily", which this build does not declare')
        expect.equal(load(optionalRegistry({ "other" }), data).ok, false, "only the listed name is skipped")
    end)

    spec.test("an optional path with dots skips a nested field only", function(expect)
        local listed = optionalRegistry({ "pet.nickname" })
        local nested: { [string]: unknown } = { coins = { balance = 3, pet = { name = "a", nickname = "b" } } }
        expect.equal(load(listed, nested).ok, true)
        local top: { [string]: unknown } = { coins = { balance = 3, nickname = "b", pet = { name = "a" } } }
        expect.equal(load(listed, top).ok, false, "the same name at the top is not the nested path")
        expect.equal(load(optionalRegistry(nil), nested).ok, false)
    end)

    spec.test("an optional name the default holds, or whose record it lacks, fails at declaration", function(expect)
        local held = expect.fails(function()
            optionalRegistry({ "balance" })
        end)
        expect.truthy(
            string.find(held, 'lists "balance" as optional, but its default already holds it', 1, true) ~= nil
        )
        local nested = expect.fails(function()
            optionalRegistry({ "pet.name" })
        end)
        expect.truthy(string.find(nested, 'lists "pet.name"', 1, true) ~= nil)
        local orphan = expect.fails(function()
            optionalRegistry({ "bag.size" })
        end)
        expect.truthy(string.find(orphan, 'has no record "bag"', 1, true) ~= nil)
    end)
end
