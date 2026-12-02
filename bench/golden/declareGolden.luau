-- The game whose records are golden (requirement A35): the slices every later build declares,
-- whose declarations may only grow as a minor version allows (a migration step appended, a field
-- added to a default, a slice added). With `legacy`, the build before the migration of `level`:
-- the level stored as a bare number, as an older build wrote it.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local asTable = require("../../src/libraries/asTable")
local compactSerializer = require("../../src/serializers/compact/compactSerializer")
local createStore = require("../../src/core/store/createStore")
local plainSerializer = require("../../src/serializers/compact/plainSerializer")

-- A bag of items sold and bought: any table with a table of owned items and a list.
local function validBag(value: unknown): boolean
    local fields = asTable(value)
    return fields ~= nil and asTable(fields.owned) ~= nil and asTable(fields.items) ~= nil
end

local function declareGolden(world: TestingTypes.MemoryWorld, jobId: string, legacy: boolean): GoldenTypes.Golden
    local services = world.server(jobId)
    local store = createStore({
        services = services,
        storeName = GoldenFormat.STORE_NAME,
        kinds = { slot = { maxSlots = 2 }, member = {} },
    })
    local coins = store.slice<<GoldenTypes.Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data: GoldenTypes.Coins): number
                return data.balance
            end,
        },
    })
    local bag = store.slice<<GoldenTypes.Bag>>({
        key = "bag",
        default = { owned = { starter = true }, items = {} },
        validate = validBag,
    })
    local settings = store.slice<<GoldenTypes.Settings>>({
        key = "settings",
        default = { music = true, volume = 5 },
        reconcile = true,
    })
    local level: KuraTypes.Slice<GoldenTypes.Level>? = nil
    local legacyLevel: KuraTypes.Slice<number>? = nil
    if legacy then
        legacyLevel = store.slice<<number>>({ key = "level", default = 1 })
    else
        level = store.slice<<GoldenTypes.Level>>({
            key = "level",
            default = { level = 1 },
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return { level = if type(old) == "number" then old else 1 }
                    end,
                },
            },
        })
    end
    local shape: GoldenTypes.Packed = { stars = 0, title = "" }
    local packed = store.slice<<GoldenTypes.Packed>>({
        key = "packed",
        default = shape,
        serializer = compactSerializer(plainSerializer(shape)),
    })
    local build = store.slice<<GoldenTypes.Build>>({ key = "build", default = { blocks = 0 }, kind = "slot" })
    local plot = store.slice<<GoldenTypes.Plot>>({ key = "plot", default = { score = 0 }, kind = "member" })
    return {
        services = services,
        store = store,
        coins = coins,
        bag = bag,
        settings = settings,
        packed = packed,
        build = build,
        plot = plot,
        level = level,
        legacyLevel = legacyLevel,
    }
end

return declareGolden
