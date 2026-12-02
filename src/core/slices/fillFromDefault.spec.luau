-- Filling a stored slice from its default at load (requirement A2): a missing top-level field gets
-- a copy of its default, a field the record holds is filled inside only with `reconcile`, and a
-- `reconcile` slice whose default holds a table of owned items is warned of at its declaration.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local fillFromDefault = require("./fillFromDefault")

local USER_ID = 1234567890

type Shop = { coins: number, owned: { [string]: boolean } }
type Settings = { audio: { music: boolean, volume: number, sfx: boolean? } }

-- Accepts any table with a table under `owned`: the inferred validator would ask for every item
-- of the default, so a game that sells one gives its own.
local function validShop(value: unknown): boolean
    local fields = asTable(value)
    return fields ~= nil and asTable(fields.owned) ~= nil
end

local function hasStarter(value: Shop?): boolean?
    return if value == nil then nil else value.owned.starter
end

return function(spec: SpecTypes.Spec)
    spec.test("a missing field gets a copy of its default; a held one is filled inside with deep only", function(expect)
        local default = { balance = 0, nested = { on = true, level = 1 }, list = { 1 } }
        local stored = { balance = 9, nested = { on = false }, old = "kept" }
        expect.equal(
            fillFromDefault(stored, default, false),
            { balance = 9, nested = { on = false }, list = { 1 }, old = "kept" },
            "only the top-level field the record lacks"
        )
        expect.equal(
            fillFromDefault(stored, default, true),
            { balance = 9, nested = { on = false, level = 1 }, list = { 1 }, old = "kept" },
            "deep"
        )
        expect.equal(stored.nested, { on = false }, "the stored value is not changed")
        local copied = fillFromDefault({}, default, false) :: { nested: { on: boolean } } -- the table filled just above
        expect.truthy(copied.nested ~= default.nested, "a copy, never the default's own table")
    end)

    spec.test("without reconcile, an item the player sold does not come back at the next load", function(expect)
        local world = createMemoryWorld()
        local function build(jobId: string, reconcile: boolean?)
            local store = createStore({ services = world.server(jobId), storeName = "spec" })
            local shop = store.slice<<Shop>>({
                key = "shop",
                default = { coins = 0, owned = { starter = true } },
                validate = validShop,
                reconcile = reconcile,
            })
            return store, shop
        end
        local first, shop = build("job-a", nil)
        local loaded = first.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        expect.equal(hasStarter(first.read(USER_ID, shop)), true, "a new player gets the starter item")
        shop.update(USER_ID, function(data: Shop): Shop?
            local owned: { [string]: boolean } = {}
            for item, held in data.owned do
                if item ~= "starter" then
                    owned[item] = held
                end
            end
            return { coins = data.coins + 5, owned = owned }
        end)
        if loaded.ok then
            expect.equal(first.releaseAsync(loaded.value), "Saved")
        end

        local again, sameShop = build("job-b", nil)
        local second = again.loadAsync(USER_ID)
        expect.truthy(second.ok)
        expect.equal(hasStarter(again.read(USER_ID, sameShop)), nil, "sold, and still sold")
        local value = again.read(USER_ID, sameShop)
        expect.equal(if value ~= nil then value.coins else nil, 5)

        -- The trap reconcile warns of: the same record, loaded by a build that sets it.
        if second.ok then
            again.releaseAsync(second.value)
        end
        local deep, deepShop = build("job-c", true)
        expect.truthy(deep.loadAsync(USER_ID).ok)
        expect.equal(hasStarter(deep.read(USER_ID, deepShop)), true, "a deep fill gives the item back")
    end)

    spec.test("with reconcile, a field added inside a nested table appears in an old record", function(expect)
        local world = createMemoryWorld()
        local older = createStore({ services = world.server("job-a"), storeName = "spec" })
        older.slice<<Settings>>({ key = "settings", default = { audio = { music = true, volume = 1 } } })
        local first = older.loadAsync(USER_ID)
        if first.ok then
            expect.equal(older.releaseAsync(first.value), "Saved")
        end

        -- Without the option, the old record misses the field its inferred validator asks for: the
        -- load is refused, and its warning names the option.
        local strict = createStore({ services = world.server("job-c"), storeName = "spec" })
        strict.slice<<Settings>>({ key = "settings", default = { audio = { music = true, volume = 1, sfx = true } } })
        local result = strict.loadAsync(USER_ID)
        expect.equal(if result.ok then "Loaded" else result.reason, "Corrupt")
        local warning = world.warnings[1] or ""
        expect.truthy(
            string.find(warning, "reconcile = true", 1, true) ~= nil,
            `the refusal names the option: {warning}`
        )
        table.clear(world.warnings)

        local newer = createStore({ services = world.server("job-b"), storeName = "spec" })
        local settings = newer.slice<<Settings>>({
            key = "settings",
            default = { audio = { music = true, volume = 1, sfx = true } },
            reconcile = true,
        })
        local loaded = newer.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        local value = newer.read(USER_ID, settings)
        expect.equal(if value ~= nil then value.audio.sfx else nil, true, "settings.audio.sfx filled")
        expect.equal(#world.warnings, 0, "a table of booleans and numbers warns of nothing")
    end)

    spec.test("an array the value holds is left as it is, even under a default of fields", function(expect)
        -- Read-back seed 259: an empty `{ starter = true }` became `{ 1 }`, and the deep fill
        -- gave back `{ 1, starter = true }`, a table no load reads (Corrupt).
        local default = { owned = { starter = true, badge = true }, coins = 0 }
        expect.equal(
            fillFromDefault({ owned = { 1 }, coins = 3 }, default, true),
            { owned = { 1 }, coins = 3 },
            "the array is kept, the other fields still filled"
        )
        expect.equal(fillFromDefault({ 4, 5 }, default, true), { 4, 5 }, "a value that is an array")
    end)

    spec.test("reconcile on a default that holds owned items warns once, at the declaration", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("job-a"), storeName = "spec" })
        store.slice<<Shop>>({
            key = "shop",
            default = { coins = 0, owned = { starter = true } },
            validate = validShop,
            reconcile = true,
        })
        expect.equal(#world.warnings, 1)
        local warning = world.warnings[1] or ""
        expect.truthy(string.find(warning, '"owned"', 1, true) ~= nil, warning)
        expect.truthy(string.find(warning, "isNew", 1, true) ~= nil, "the fix is named")
        store.slice({ key = "levels", default = { scores = { a = 1, b = 2 } } })
        store.slice({ key = "mixed", default = { flags = { a = true, n = 1 }, empty = {} }, reconcile = true })
        expect.equal(#world.warnings, 1, "no option, or a table neither all booleans nor all numbers")
    end)
end
