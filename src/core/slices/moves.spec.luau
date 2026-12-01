-- Moves between slices at load (requirement S6, design 30.3, 30.4): a rename from a retired slice,
-- a merge, a split checked by its totals, a slice added to the game that receives a move, a move
-- added too late, and an older build that refuses what a move wrote.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareRetired = require("./declareRetired")
local declareSlice = require("./declareSlice")
local prepareLoad = require("./prepareLoad")

type Migration = PlayerDataTypes.Migration
type Fields = { [unknown]: unknown }

local function recordWith(data: { [string]: unknown }, versions: { [string]: number }?): RecordTypes.Record
    return { format = 2, data = data, meta = { owner = { epoch = 1, renewCount = 0 }, versions = versions }, zones = {} }
end

local function fields(value: unknown): Fields
    return asTable(value) or {}
end

local function number(value: unknown): number
    return if type(value) == "number" then value else 0
end

local function empty(): SliceTypes.Registry
    return { slices = {}, order = {} }
end

-- The inventory and the wallet of design 30.2: the inventory renames `gold` to `coins` (step 1,
-- "coinsRenamed"), the wallet takes the coins (its step 1), the inventory drops them (step 2).
-- `dropped` false is an inventory that forgets to drop them; `moved` false a wallet that forgets
-- to take them.
local function shop(dropped: boolean, moved: boolean, loses: boolean): SliceTypes.Registry
    local registry = empty()
    local function coinsOf(value: unknown): number
        return number(fields(value).coins)
    end
    declareSlice(registry, {
        key = "inventory",
        default = { items = {} },
        migrations = {
            {
                label = "coinsRenamed",
                up = function(old: unknown): unknown
                    local value = table.clone(fields(old))
                    value.coins, value.gold = value.gold, nil
                    return value
                end,
            },
            {
                label = "coinsDropped",
                up = function(old: unknown): unknown
                    local value = table.clone(fields(old))
                    if dropped then
                        value.coins = nil
                    end
                    return value
                end,
            },
        },
    })
    local loss: { [string]: boolean }? = if loses then { coins = true } else nil
    declareSlice(registry, {
        key = "wallet",
        default = { coins = 0 },
        migrations = {
            {
                reads = { inventory = "coinsRenamed" },
                move = function(old: unknown, sources: { [string]: unknown }): unknown
                    local before = if old == nil then 0 else coinsOf(old)
                    return { coins = before + (if moved then coinsOf(sources.inventory) else 0) }
                end,
                totals = {
                    coins = function(slices: { [string]: unknown }): number
                        return coinsOf(slices.inventory) + coinsOf(slices.wallet)
                    end,
                },
                loses = loss,
            },
        },
    })
    return registry
end

return function(spec: SpecTypes.Spec)
    spec.test("a rename: a retired slice moves into a new one and leaves the key", function(expect)
        local registry = empty()
        declareRetired(registry, { key = "pets" }, nil)
        declareSlice(registry, {
            key = "companions",
            default = { list = {} },
            migrations = {
                {
                    reads = { pets = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        return { list = sources.pets or {} }
                    end,
                },
            },
        })
        local stored = recordWith({ pets = { "cat", "dog" } })
        local prepared = prepareLoad(registry, stored, false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data, { companions = { list = { "cat", "dog" } } })
        expect.equal(prepared.versions, { pets = 1, companions = 1 })
        expect.equal(prepared.removed, { "pets" })
        expect.equal(prepared.migrated, { "companions", "pets" })
        expect.equal(stored.data.pets, { "cat", "dog" }, "the record itself is untouched")

        local fresh = prepareLoad(registry, recordWith({}), false)
        expect.equal(fresh.data, { companions = { list = {} } }, "a new player runs no move")
        expect.equal(fresh.versions, { pets = 1, companions = 1 })

        local done = prepareLoad(
            registry,
            recordWith({ companions = { list = { "cat" } } }, { pets = 1, companions = 1 }),
            false
        )
        expect.equal(done.data, { companions = { list = { "cat" } } }, "a record moved already runs nothing")
        expect.equal(done.migrated, {})
    end)

    spec.test("an older build that still declares the slice refuses a record a move ran on", function(expect)
        local older = empty()
        declareSlice(older, { key = "pets", default = {} })
        local prepared = prepareLoad(older, recordWith({ companions = {} }, { pets = 1, companions = 1 }), false)
        expect.equal(prepared.reason, "NewerData")
        local newer = empty()
        declareRetired(newer, { key = "pets" }, nil)
        expect.equal(prepareLoad(newer, recordWith({}, { pets = 2 }), false).reason, "NewerData")
    end)

    spec.test("a merge: two slices into one, counted by its totals", function(expect)
        local registry = empty()
        declareRetired(registry, { key = "silver" }, nil)
        declareRetired(registry, { key = "gold" }, nil)
        declareSlice(registry, {
            key = "purse",
            default = { coins = 0 },
            migrations = {
                {
                    reads = { silver = "retired", gold = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        return { coins = number(sources.silver) + number(sources.gold) * 10 }
                    end,
                    totals = {
                        value = function(slices: { [string]: unknown }): number
                            return number(slices.silver) + number(slices.gold) * 10 + number(fields(slices.purse).coins)
                        end,
                    },
                },
            },
        })
        local prepared = prepareLoad(registry, recordWith({ silver = 7, gold = 2 }), false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data, { purse = { coins = 27 } })
        expect.equal(prepared.removed, { "silver", "gold" })
    end)

    spec.test("a split: the source runs to its label, the move, then the step that drops", function(expect)
        local prepared =
            prepareLoad(shop(true, true, false), recordWith({ inventory = { items = { "sword" }, gold = 40 } }), false)
        expect.equal(prepared.ok, true, prepared.detail)
        expect.equal(prepared.data, { inventory = { items = { "sword" } }, wallet = { coins = 40 } })
        expect.equal(prepared.versions, { inventory = 2, wallet = 1 })
        expect.equal(prepared.migrated, { "inventory", "wallet" })
    end)

    spec.test("a split that drops or doubles a coin is refused by its totals", function(expect)
        local stored = recordWith({ inventory = { items = {}, gold = 40 } })
        local doubled = prepareLoad(shop(false, true, false), stored, false)
        expect.equal(doubled.reason, "MigrationFailed")
        expect.truthy(
            string.find(doubled.detail or "", 'the total "coins" was 40 before the move and is 80 after it', 1, true)
                ~= nil,
            doubled.detail
        )
        local lost = prepareLoad(shop(true, false, false), stored, false)
        expect.equal(lost.reason, "MigrationFailed")
        expect.truthy(string.find(lost.detail or "", "does not name it in loses", 1, true) ~= nil, lost.detail)
        local declared = prepareLoad(shop(true, false, true), stored, false)
        expect.equal(declared.ok, true, "a loss the move declares")
        expect.equal(stored.data.inventory, { items = {}, gold = 40 }, "the record is untouched")
    end)

    spec.test("a slice added to the game receives a move on a record that exists", function(expect)
        local prepared =
            prepareLoad(shop(true, true, false), recordWith({ inventory = { items = {}, gold = 5 } }), false)
        expect.equal(prepared.data.wallet, { coins = 5 })
        local fresh = prepareLoad(shop(true, true, false), recordWith({}), false)
        expect.equal(fresh.data, { inventory = { items = {} }, wallet = { coins = 0 } }, "a new player")
        expect.equal(fresh.migrated, {})
    end)

    spec.test("a move added after its source dropped what it reads is refused", function(expect)
        local stored = recordWith({ inventory = { items = {} }, wallet = { coins = 3 } }, { inventory = 2 })
        local prepared = prepareLoad(shop(true, true, false), stored, false)
        expect.equal(prepared.reason, "MigrationFailed")
        expect.truthy(
            string.find(
                prepared.detail or "",
                'the move slice "wallet" step 1 reads inventory after step 1, and the record holds inventory at step 2',
                1,
                true
            ) ~= nil,
            prepared.detail
        )
        -- A wallet the record never held, beside an inventory past its label: from the default.
        local unheld =
            prepareLoad(shop(true, true, false), recordWith({ inventory = { items = {} } }, { inventory = 2 }), false)
        expect.equal(unheld.data.wallet, { coins = 0 })
    end)

    spec.test("a move that raises refuses the load, naming the step", function(expect)
        local registry = empty()
        declareRetired(registry, { key = "old" }, nil)
        local steps: { Migration } = {
            {
                label = "takeOld",
                reads = { old = "retired" },
                move = function(): unknown
                    error("cannot move")
                end,
            },
        }
        declareSlice(registry, { key = "new", default = {}, migrations = steps })
        local prepared = prepareLoad(registry, recordWith({ old = { 1 } }), false)
        expect.equal(prepared.reason, "MigrationFailed")
        expect.truthy(
            string.find(prepared.detail or "", 'slice "new" step 1 ("takeOld")', 1, true) ~= nil,
            prepared.detail
        )
    end)
end
