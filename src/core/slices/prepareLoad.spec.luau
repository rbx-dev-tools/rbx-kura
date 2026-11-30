-- What a load makes of a stored record (design 10): filling, migrations, refusals.
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareSlice = require("./declareSlice")
local prepareLoad = require("./prepareLoad")

local function recordWith(data: { [string]: unknown }, migrations: { string }): RecordTypes.Record
    return {
        format = 1,
        data = data,
        meta = { owner = { epoch = 1, renewCount = 0 }, migrations = migrations },
        zones = {},
    }
end

-- A registry with one slice of coins that went from a number to a table, then gained a field.
local function registry(failing: boolean): SliceTypes.Registry
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    declareSlice(slices, {
        key = "coins",
        default = { balance = 0, gems = 0 },
        studio = { balance = 10000, gems = 50 },
        migrations = {
            {
                name = "balance-table",
                up = function(old: unknown): unknown
                    if failing then
                        error("boom")
                    end
                    return { balance = old }
                end,
            },
        },
    })
    declareSlice(slices, { key = "settings", default = { music = true } })
    return slices
end

return function(spec: SpecTypes.Spec)
    spec.test("a new player starts from the defaults, or from `studio` in Studio", function(expect)
        local prepared = prepareLoad(registry(false), recordWith({}, {}), false)
        expect.equal(prepared.ok, true)
        expect.equal(prepared.data, { coins = { balance = 0, gems = 0 }, settings = { music = true } })
        expect.equal(prepared.migrations, { "coins/balance-table" }, "a fresh slice is in the newest shape")
        local inStudio = prepareLoad(registry(false), recordWith({}, {}), true)
        expect.equal(inStudio.data.coins, { balance = 10000, gems = 50 })
    end)

    spec.test("a stored slice is migrated on a copy, then filled from the default", function(expect)
        local stored = recordWith({ coins = 120, seasonPass = { tier = 3 } }, {})
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.data.coins, { balance = 120, gems = 0 })
        expect.equal(prepared.migrations, { "coins/balance-table" })
        expect.equal(prepared.data.seasonPass, nil, "a slice this build does not declare is not looked at")
        expect.equal(stored.data.coins, 120, "the record is untouched")
    end)

    spec.test("a migration the record lists does not run again", function(expect)
        local stored = recordWith({ coins = { balance = 7 } }, { "coins/balance-table" })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.data.coins, { balance = 7, gems = 0 })
        expect.equal(prepared.migrations, {})
    end)

    spec.test("a migration this build does not know refuses the load: NewerData", function(expect)
        local stored = recordWith({ coins = { balance = 7 } }, { "coins/balance-table", "coins/split-gems" })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "NewerData")
        local foreign = recordWith({}, { "seasonPass/tiers" })
        expect.equal(prepareLoad(registry(false), foreign, false).ok, true, "of a slice of another place: ignored")
    end)

    spec.test("a failing migration refuses the load: MigrationFailed", function(expect)
        local prepared = prepareLoad(registry(true), recordWith({ coins = 120 }, {}), false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "MigrationFailed")
    end)

    spec.test("a slice that does not validate refuses the load and is never reset: Corrupt", function(expect)
        local stored = recordWith({ coins = { balance = "many" } }, { "coins/balance-table" })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "Corrupt")
        local kept = asTable(stored.data.coins)
        expect.equal(if kept then kept.balance else nil, "many")
    end)

    spec.test("a stored buffer that would reach a live value refuses the load, unless migrated", function(expect)
        local function anything(_: unknown): boolean
            return true
        end
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, { key = "blob", default = { data = "" }, validate = anything })
        local stored = recordWith({ blob = { data = buffer.fromstring("\0\255") } }, {})
        local prepared = prepareLoad(slices, stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "Corrupt")

        local migrated: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(migrated, {
            key = "blob",
            default = { data = "" },
            validate = anything,
            migrations = {
                {
                    name = "bytes-in-a-string",
                    up = function(old: unknown): unknown
                        local fields = asTable(old)
                        local data = if fields then fields.data else nil
                        return { data = if type(data) == "buffer" then buffer.tostring(data) else data }
                    end,
                },
            },
        })
        local fixed = prepareLoad(migrated, stored, false)
        expect.equal(fixed.ok, true)
        expect.equal(fixed.data.blob, { data = "\0\255" })
    end)
end
