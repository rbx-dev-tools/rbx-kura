-- The checks that need every slice (requirements S6, A15, design 30.6), run once when the
-- declarations are sealed: each refused declaration with its message, the retired label, the
-- order of the steps across slices, and no declaration after the seal.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local declareRetired = require("./declareRetired")
local declareSlice = require("./declareSlice")
local declareTotal = require("./declareTotal")
local sealDeclarations = require("./sealDeclarations")

type Migration = PlayerDataTypes.Migration

local function same(value: unknown): unknown
    return value
end

local function take(old: unknown): unknown
    return old
end

-- One step, typed where it is written: the old solver takes the shape of the first entry for a
-- whole list written inline.
local function step(migration: Migration): Migration
    return migration
end

local function empty(): SliceTypes.Registry
    return { slices = {}, order = {} }
end

-- The inventory of design 30.2: its coins are renamed at step 2 and leave at step 3.
local INVENTORY: { Migration } = {
    { up = same },
    { label = "coinsRenamed", up = same },
    { up = same },
}

local function moveFrom(reads: { [string]: string }): { Migration }
    return { { reads = reads, move = take } }
end

return function(spec: SpecTypes.Spec)
    spec.test("a move reads a label of a declared slice; the steps run in one order", function(expect)
        local registry = empty()
        declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
        declareSlice(registry, { key = "wallet", default = {}, migrations = moveFrom({ inventory = "coinsRenamed" }) })
        expect.equal(sealDeclarations(registry, "the spec"), nil)
        local seal = registry.seal
        assert(seal ~= nil, "sealed")
        expect.equal(seal.order, {
            { key = "inventory", version = 1 },
            { key = "inventory", version = 2 },
            { key = "wallet", version = 1 },
            { key = "inventory", version = 3 },
        })
        expect.equal(seal.reads, { wallet = { [1] = { inventory = 2 } } })
        expect.equal(seal.renamedFrom, {})
        expect.equal(sealDeclarations(registry, "the spec"), nil, "a second call answers what the first found")
    end)

    spec.test("a retired slice is read with the label retired, after its last step", function(expect)
        local registry = empty()
        declareRetired(registry, { key = "pets", migrations = { { up = same } } }, "pets.luau:1")
        declareSlice(registry, { key = "companions", default = {}, migrations = moveFrom({ pets = "retired" }) })
        expect.equal(sealDeclarations(registry, "the spec"), nil)
        local seal = registry.seal
        assert(seal ~= nil, "sealed")
        expect.equal(seal.reads, { companions = { [1] = { pets = 1 } } })
        expect.equal(seal.renamedFrom, { companions = { "pets" } })
        expect.equal(seal.order, { { key = "pets", version = 1 }, { key = "companions", version = 1 } })
        local message = expect.fails(function()
            declareSlice(registry, { key = "late", default = {} })
        end, "a slice declared after the seal")
        expect.truthy(
            string.find(message, 'late slice: "late" at ? is declared after the spec:', 1, true) ~= nil,
            message
        )
        -- The cast hands over a field the type refuses: the declaration checks it at run time.
        local withDefault = ({ key = "pets", default = {} } :: unknown) :: PlayerDataTypes.RetiredSliceDefinition
        expect.fails(function()
            declareRetired(empty(), withDefault, nil)
        end, "a retired slice with a field it does not take")
    end)

    spec.test("a slice and a retired slice share no key", function(expect)
        local registry = empty()
        declareRetired(registry, { key = "pets" }, "old.luau:3")
        local message = expect.fails(function()
            declareSlice(registry, { key = "pets", default = {}, site = "new.luau:7" })
        end, "the same key twice")
        expect.truthy(string.find(message, "at old.luau:3 and at new.luau:7", 1, true) ~= nil, message)
    end)

    spec.test("each move that cannot work is refused with its message", function(expect)
        local function down(): unknown
            return nil
        end
        local cases: { [string]: { declare: (registry: SliceTypes.Registry) -> (), says: string } } = {
            ["an unknown slice"] = {
                declare = function(registry)
                    declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
                    declareSlice(
                        registry,
                        { key = "wallet", default = {}, migrations = moveFrom({ inventry = "coinsRenamed" }) }
                    )
                end,
                says = 'wallet step 1 reads "inventry", which is not a declared slice',
            },
            ["an unknown label"] = {
                declare = function(registry)
                    declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
                    declareSlice(
                        registry,
                        { key = "wallet", default = {}, migrations = moveFrom({ inventory = "coinsRenamd" }) }
                    )
                end,
                says = 'wallet step 1 reads inventory after "coinsRenamd", which is not a label of inventory',
            },
            ["the retired label on a live slice"] = {
                declare = function(registry)
                    declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
                    declareSlice(
                        registry,
                        { key = "wallet", default = {}, migrations = moveFrom({ inventory = "retired" }) }
                    )
                end,
                says = 'wallet step 1 reads inventory after "retired", which is not a label of inventory',
            },
            ["a label on the last step"] = {
                declare = function(registry)
                    declareSlice(registry, {
                        key = "inventory",
                        default = {},
                        migrations = { { up = same }, { label = "coinsRenamed", up = same } },
                    })
                    declareSlice(
                        registry,
                        { key = "wallet", default = {}, migrations = moveFrom({ inventory = "coinsRenamed" }) }
                    )
                end,
                says = 'wallet step 1 reads inventory after its last step "coinsRenamed": the step that drops what moved must come after it, in the same build',
            },
            ["a move of its own slice"] = {
                declare = function(registry)
                    declareSlice(registry, {
                        key = "wallet",
                        default = {},
                        migrations = {
                            step({ label = "opened", up = same }),
                            step({ reads = { wallet = "opened" }, move = take }),
                        },
                    })
                end,
                says = "wallet step 2 reads wallet itself",
            },
            ["a way back on the step that drops"] = {
                declare = function(registry)
                    declareSlice(registry, {
                        key = "inventory",
                        default = {},
                        migrations = {
                            { up = same },
                            { label = "coinsRenamed", up = same },
                            { up = same, down = down },
                        },
                    })
                    declareSlice(
                        registry,
                        { key = "wallet", default = {}, migrations = moveFrom({ inventory = "coinsRenamed" }) }
                    )
                end,
                says = "inventory step 3 drops what wallet step 1 moves, and cannot declare a way back",
            },
            ["no totals into a slice with totals"] = {
                declare = function(registry)
                    declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
                    local wallet = declareSlice(registry, {
                        key = "wallet",
                        default = {},
                        migrations = moveFrom({ inventory = "coinsRenamed" }),
                    })
                    declareTotal(wallet, "coins", function(): number
                        return 0
                    end, false)
                end,
                says = "wallet step 1 moves into a slice that declares totals, and declares none",
            },
            ["a cycle"] = {
                declare = function(registry)
                    declareSlice(registry, {
                        key = "wallet",
                        default = {},
                        migrations = {
                            step({ label = "opened", reads = { inventory = "coinsRenamed" }, move = take }),
                            step({ up = same }),
                        },
                    })
                    declareSlice(registry, {
                        key = "inventory",
                        default = {},
                        migrations = {
                            step({ up = same }),
                            step({ label = "coinsRenamed", reads = { wallet = "opened" }, move = take }),
                            step({ up = same }),
                        },
                    })
                end,
                says = 'the moves between slices form a cycle: wallet step 1 ("opened") reads inventory after step 2 ("coinsRenamed"), and inventory step 2 ("coinsRenamed") reads wallet after step 1 ("opened"). Move one of them to a later step.',
            },
        }
        for name, case in cases do
            local registry = empty()
            case.declare(registry)
            local problem = sealDeclarations(registry, "the spec") or ""
            expect.truthy(string.find(problem, case.says, 1, true) ~= nil, `{name}: {problem}`)
        end
    end)

    spec.test("a move stays inside one kind of record (N7)", function(expect)
        local registry = empty()
        declareSlice(registry, { key = "inventory", default = {}, migrations = INVENTORY })
        declareSlice(registry, {
            key = "slotWallet",
            kind = "slot",
            default = {},
            migrations = moveFrom({ inventory = "coinsRenamed" }),
        })
        expect.equal(
            sealDeclarations(registry, "the spec"),
            "slotWallet step 1 reads inventory, a slice of another kind of record: a move stays inside one kind"
        )
    end)
end
