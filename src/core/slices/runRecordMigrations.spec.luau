-- Record migrations (requirement S6, design 24.2), as a load runs them: rename, merge and split,
-- the totals measured before and after, and the history a renamed slice takes over.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareRecordMigration = require("./declareRecordMigration")
local declareSlice = require("./declareSlice")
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

-- How many entries a list of a slice holds, nil counting none.
local function count(slices: Slices, key: string): number
    local list = asTable(slices[key])
    return if list then #list else 0
end

-- The items of every slice named, in one list.
local function itemsOf(slices: Slices, keys: { string }): number
    local total = 0
    for _, key in keys do
        total += count(slices, key)
    end
    return total
end

local function listedOf(prepared: SliceTypes.Prepared): { [string]: boolean }
    local listed: { [string]: boolean } = {}
    for _, name in prepared.migrations do
        listed[name] = true
    end
    return listed
end

-- `pets` becomes `companions`. `companions` declares the migration `named`, which already ran on
-- `pets` in the record.
local function renaming(): SliceTypes.Registry
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    declareSlice(slices, {
        key = "companions",
        default = {},
        validate = function(value: unknown): boolean
            return asTable(value) ~= nil
        end,
        migrations = {
            {
                name = "named",
                up = function(old: unknown): unknown
                    return old
                end,
            },
        },
    })
    declareRecordMigration(slices, {
        name = "rename-pets",
        reads = { "pets" },
        writes = { "companions" },
        up = function(given: Slices): Slices
            return { companions = given.pets }
        end,
        down = function(given: Slices): Slices
            return { pets = given.companions }
        end,
    })
    return slices
end

-- `inventory` is split in `weapons` and `armor`, with a total that counts the items of all three.
local function splitting(drop: boolean, raise: boolean, loses: boolean): SliceTypes.Registry
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    local function countItems(data: unknown): number
        local list = asTable(data)
        return if list then #list else 0
    end
    for _, key in { "weapons", "armor" } do
        declareSlice(slices, { key = key, default = {}, totals = { items = countItems } })
    end
    local definition: PlayerDataTypes.RecordMigration = {
        name = "split-inventory",
        reads = { "inventory" },
        writes = { "weapons", "armor" },
        up = function(given: Slices): Slices
            local weapons: { string } = {}
            local armor: { string } = {}
            local inventory: { [unknown]: unknown } = asTable(given.inventory) or {}
            for _, item in inventory do
                local name = tostring(item)
                table.insert(if string.sub(name, 1, 6) == "sword-" then weapons else armor, name)
            end
            if drop then
                table.remove(armor)
            elseif raise then
                table.insert(weapons, "sword-copy")
            end
            return { weapons = weapons, armor = armor }
        end,
        totals = {
            items = function(given: Slices): number
                return itemsOf(given, { "inventory", "weapons", "armor" })
            end,
        },
        loses = if loses then { items = true } else nil,
    }
    declareRecordMigration(slices, definition)
    return slices
end

return function(spec: SpecTypes.Spec)
    spec.test("a rename moves the stored value, removes the old key and lists itself under both", function(expect)
        local stored = recordWith({ pets = { "cat", "dog" } }, { "pets/named" })
        local prepared = prepareLoad(renaming(), stored, false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data.companions, { "cat", "dog" })
        expect.equal(prepared.data.pets, nil)
        expect.equal(prepared.removed, { "pets" })
        local listed = listedOf(prepared)
        expect.truthy(listed["pets/rename-pets"] and listed["companions/rename-pets"])
        expect.truthy(listed["companions/named"], "the history of pets is taken over, not run again")
        expect.equal(stored.data.pets, { "cat", "dog" }, "the record is untouched")
    end)

    spec.test("a record the rename already ran on is not migrated again", function(expect)
        local stored = recordWith(
            { companions = { "cat" } },
            { "pets/named", "pets/rename-pets", "companions/rename-pets", "companions/named" }
        )
        local prepared = prepareLoad(renaming(), stored, false)
        expect.equal(prepared.ok, true)
        expect.equal(prepared.data.companions, { "cat" })
        expect.equal(prepared.migrations, {})
        expect.equal(prepared.removed, nil)
    end)

    spec.test("a new player has nothing to move: the migration is listed as done", function(expect)
        local prepared = prepareLoad(renaming(), recordWith({}, {}), false)
        expect.equal(prepared.ok, true)
        expect.equal(prepared.data.companions, {})
        local listed = listedOf(prepared)
        expect.truthy(listed["companions/rename-pets"] and listed["companions/named"])
    end)

    spec.test("a rename and its way back give the stored value back", function(expect)
        local slices = renaming()
        local declared: { PlayerDataTypes.RecordMigration } = slices.recordMigrations or {}
        local migration = declared[1]
        local down = migration.down
        local before: Slices = { pets = { "cat", "dog" } }
        local back: Slices? = nil
        if down ~= nil then
            back = down(migration.up(before))
        end
        expect.equal(back, before)
    end)

    spec.test("a merge puts two slices in one and removes both", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, { key = "wallet", default = { coins = 0, gems = 0 } })
        declareRecordMigration(slices, {
            name = "merge-wallet",
            reads = { "coins", "gems" },
            writes = { "wallet" },
            up = function(given: Slices): Slices
                return { wallet = { coins = given.coins or 0, gems = given.gems or 0 } }
            end,
            totals = {
                value = function(given: Slices): number
                    local wallet = asTable(given.wallet)
                    local coins = if wallet then wallet.coins else given.coins
                    local gems = if wallet then wallet.gems else given.gems
                    return (if type(coins) == "number" then coins else 0) + (if type(gems) == "number" then gems else 0)
                end,
            },
        })
        local prepared = prepareLoad(slices, recordWith({ coins = 40, gems = 2 }, {}), false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data.wallet, { coins = 40, gems = 2 })
        table.sort(prepared.removed or {})
        expect.equal(prepared.removed, { "coins", "gems" })
    end)

    spec.test("a split states where each part goes", function(expect)
        local stored = recordWith({ inventory = { "sword-1", "helmet", "sword-2" } }, {})
        local prepared = prepareLoad(splitting(false, false, false), stored, false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data.weapons, { "sword-1", "sword-2" })
        expect.equal(prepared.data.armor, { "helmet" })
        expect.equal(prepared.removed, { "inventory" })
    end)

    spec.test("a split that drops an item is refused by the totals, unless it declares the loss", function(expect)
        local stored = recordWith({ inventory = { "sword-1", "helmet" } }, {})
        local dropped = prepareLoad(splitting(true, false, false), stored, false)
        expect.equal(dropped.reason, "MigrationFailed")
        expect.truthy(string.find(dropped.detail or "", 'lowers the total "items" from 2 to 1', 1, true) ~= nil)
        expect.equal(stored.data.inventory, { "sword-1", "helmet" }, "the record is untouched")
        local declared = prepareLoad(splitting(true, false, true), stored, false)
        expect.equal(declared.ok, true, "a loss the migration declares")
    end)

    spec.test("a split that counts an item twice is refused: a record migration creates nothing", function(expect)
        local stored = recordWith({ inventory = { "sword-1" } }, {})
        local doubled = prepareLoad(splitting(false, true, true), stored, false)
        expect.equal(doubled.reason, "MigrationFailed")
        expect.truthy(string.find(doubled.detail or "", 'raises the total "items" from 1 to 2', 1, true) ~= nil)
    end)

    spec.test("a migration that writes an undeclared key or a refused form is refused", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, { key = "name", default = "" })
        declareRecordMigration(slices, {
            name = "bad",
            reads = { "nick" },
            writes = { "name" },
            up = function(given: Slices): Slices
                return if given.nick == "x" then { other = 1 } else { name = "\xFF" }
            end,
        })
        local undeclared = prepareLoad(slices, recordWith({ nick = "x" }, {}), false)
        expect.truthy(string.find(undeclared.detail or "", 'wrote "other"', 1, true) ~= nil)
        local refused = prepareLoad(slices, recordWith({ nick = "y" }, {}), false)
        expect.equal(refused.reason, "MigrationFailed")
        expect.truthy(string.find(refused.detail or "", "not valid UTF-8", 1, true) ~= nil)
    end)

    spec.test("an older build that declares a slice the migration touched refuses: NewerData", function(expect)
        local older: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(older, { key = "pets", default = {} })
        local migrated = prepareLoad(renaming(), recordWith({ pets = { "cat" } }, {}), false)
        local stored = recordWith({ companions = { "cat" } }, migrated.migrations)
        local prepared = prepareLoad(older, stored, false)
        expect.equal(prepared.reason, "NewerData")
        expect.truthy(string.find(prepared.detail or "", "pets/rename-pets", 1, true) ~= nil)
    end)

    spec.test("a declaration that cannot work raises", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "a",
            default = 0,
            totals = {
                a = function(value: unknown): number
                    return if type(value) == "number" then value else 0
                end,
            },
        })
        declareSlice(slices, {
            key = "b",
            default = 0,
            migrations = {
                {
                    name = "m",
                    up = function(old: unknown): unknown
                        return old
                    end,
                },
            },
        })
        local function up(given: Slices): Slices
            return given
        end
        local cases: { { name: string, definition: PlayerDataTypes.RecordMigration } } = {
            { name = "a slash", definition = { name = "x/y", reads = { "z" }, writes = {}, up = up } },
            { name = "reads nothing", definition = { name = "x", reads = {}, writes = { "b" }, up = up } },
            {
                name = "writes an undeclared slice",
                definition = { name = "x", reads = { "z" }, writes = { "c" }, up = up },
            },
            {
                name = "writes totals unmeasured",
                definition = { name = "x", reads = { "z" }, writes = { "a" }, up = up },
            },
            { name = "removes a declared slice", definition = { name = "x", reads = { "b" }, writes = {}, up = up } },
            {
                name = "a slice's migration name",
                definition = { name = "m", reads = { "z" }, writes = { "b" }, up = up },
            },
            {
                name = "loses an unmeasured total",
                definition = { name = "x", reads = { "z" }, writes = { "b" }, up = up, loses = { a = true } },
            },
        }
        for _, case in cases do
            local ok = pcall(declareRecordMigration, slices, case.definition)
            expect.equal(ok, false, case.name)
        end
        declareRecordMigration(slices, { name = "x", reads = { "z" }, writes = { "b" }, up = up })
        local twice: PlayerDataTypes.RecordMigration = { name = "x", reads = { "y" }, writes = {}, up = up }
        expect.equal(pcall(declareRecordMigration, slices, twice), false, "twice")
        local function same(old: unknown): unknown
            return old
        end
        local sameName: SliceTypes.Definition = { key = "c", default = 0, migrations = { { name = "x", up = same } } }
        expect.equal(pcall(declareSlice, slices, sameName), true, "a slice it does not touch may reuse the name")
    end)
end
