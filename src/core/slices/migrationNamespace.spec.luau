-- The names a record keeps of what ran on it (requirements S3, S6, design 24.2): a record migration
-- is listed apart from the steps of a slice, "<slice>/@<name>", and a slice it removes cannot be
-- declared, whichever of the two declarations comes first.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local declareRecordMigration = require("./declareRecordMigration")
local declareSlice = require("./declareSlice")
local isUnknownMigration = require("./isUnknownMigration")
local prepareLoad = require("./prepareLoad")

type Slices = { [string]: unknown }

local function recordWith(data: Slices, migrations: { string }): RecordTypes.Record
    return {
        format = 1,
        data = data,
        meta = { owner = { epoch = 1, renewCount = 0 }, migrations = migrations },
        zones = {},
    }
end

local function same(old: unknown): unknown
    return old
end

-- `pets` becomes `companions`, by a record migration named `rename`.
local function renaming(steps: { PlayerDataTypes.Migration }?): SliceTypes.Registry
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    declareSlice(slices, { key = "companions", default = {}, migrations = steps })
    declareRecordMigration(slices, {
        name = "rename",
        reads = { "pets" },
        writes = { "companions" },
        up = function(given: Slices): Slices
            return { companions = given.pets }
        end,
    })
    return slices
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "a step an older build ran on the slice under the same name does not hide the record migration",
        function(expect)
            -- An older build declared a migration `rename` of the slice `pets`, and the record lists it.
            local stored = recordWith({ pets = { "cat" } }, { "pets/rename" })
            local prepared = prepareLoad(renaming(), stored, false)
            expect.equal(prepared.ok, true, prepared.detail)
            expect.equal(prepared.data.companions, { "cat" }, "the record migration ran")
            expect.equal(prepared.data.pets, nil)
            expect.truthy(table.find(prepared.migrations, "pets/@rename") ~= nil, "listed in its own namespace")
            expect.truthy(table.find(prepared.migrations, "companions/@rename") ~= nil)

            -- Listed, it does not run again.
            local again = prepareLoad(renaming(), recordWith({ companions = { "cat" } }, prepared.migrations), false)
            expect.equal(again.ok, true, again.detail)
            expect.equal(again.migrations, {}, "nothing left to run")
        end
    )

    spec.test("a slice may name a step like a record migration that touches it, and each runs once", function(expect)
        local ran = 0
        local slices = renaming({
            {
                name = "rename",
                up = function(old: unknown): unknown
                    ran += 1
                    return old
                end,
            },
        })
        local prepared = prepareLoad(slices, recordWith({ pets = { "cat" } }, {}), false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(ran, 1, "the step of the slice ran, though the record migration has its name")
        expect.equal(prepared.data.companions, { "cat" })
        expect.equal(isUnknownMigration(slices, "companions/rename"), false)
        expect.equal(isUnknownMigration(slices, "companions/@rename"), false)
        expect.equal(isUnknownMigration(slices, "companions/@other"), true, "a record migration of a newer build")
        expect.equal(isUnknownMigration(slices, "companions/other"), true)
    end)

    spec.test("a migration of a slice cannot take the namespace of the record migrations", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        local message = expect.fails(function()
            declareSlice(slices, { key = "pets", default = {}, migrations = { { name = "@rename", up = same } } })
        end)
        expect.truthy(string.find(message, "kept for record migrations", 1, true) ~= nil, message)
    end)

    spec.test("a slice a record migration removes is refused, whichever is declared first", function(expect)
        local function instance(): PlayerDataTypes.PlayerData
            local services = createMemoryWorld().server("job-a")
            return createPlayerData(services, { game = "spec", dataVersion = 1, environment = "test" })
        end
        local move: PlayerDataTypes.RecordMigration = {
            name = "rename",
            reads = { "pets" },
            writes = { "companions" },
            up = function(given: Slices): Slices
                return { companions = given.pets }
            end,
        }
        local empty: { string } = {}

        local sliceFirst = instance()
        sliceFirst.slice({ key = "companions", default = empty })
        sliceFirst.slice({ key = "pets", default = empty })
        expect.fails(function()
            sliceFirst.recordMigration(move)
        end, "the migration declared after the slice it removes")

        local migrationFirst = instance()
        migrationFirst.slice({ key = "companions", default = empty })
        migrationFirst.recordMigration(move)
        local message = expect.fails(function()
            migrationFirst.slice({ key = "pets", default = empty })
        end, "the slice declared after the migration that removes it")
        expect.truthy(string.find(message, 'the record migration "rename" removes it', 1, true) ~= nil, message)
    end)
end
