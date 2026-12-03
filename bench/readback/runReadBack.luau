-- One run of the property "what I write, I read back" (requirement A2, guard of the 1.0
-- promise): random slices (nested tables, dictionaries of items, arrays, empty and filled
-- defaults, with and without `reconcile`, with the inferred validator or a permissive one), and
-- random changes through operations and plain updates, with saves between them. Then the record
-- is released, and loaded by another server whose build may add a migration step. Every slice must
-- read there what the game left, except what the default adds that the value lacks
-- (`expectedLoad`). Nil when it does, else the first breach, with the seed that replays it.
local KuraTypes = require("../../src/KuraTypes")
local ReadBackFormat = require("./ReadBackFormat")
local ReadBackTypes = require("./ReadBackTypes")
local applyChange = require("./applyChange")
local asTable = require("../../src/libraries/asTable")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createPrng = require("../sim/createPrng")
local createStore = require("../../src/core/store/createStore")
local expectedLoad = require("./expectedLoad")
local findDifference = require("../../src/libraries/findDifference")
local generateDefault = require("./generateDefault")
local pickChange = require("./pickChange")

type Value = { [string]: unknown }

local USER = 1234567890

-- A game's own validator that takes any table of fields: a game that sells items of its default
-- gives one, since the inferred validator asks for every field of the default.
local function anyTable(value: unknown): boolean
    return asTable(value) ~= nil
end

-- The migration step of the build that loads last, when a run declares one: it adds one field.
local function migrateUp(old: Value): unknown
    local new = table.clone(old)
    new[ReadBackFormat.MIGRATED_FIELD] = ReadBackFormat.MIGRATED_VALUE
    return new
end

local function runReadBack(seed: number): ReadBackTypes.Breach?
    local prng = createPrng(seed, 11)
    local shapes: { ReadBackTypes.SliceShape } = {}
    for index = 1, prng.integer(ReadBackFormat.MIN_SLICES, ReadBackFormat.MAX_SLICES) do
        table.insert(shapes, {
            key = `slice{index}`,
            default = generateDefault(prng, 1),
            reconcile = prng.chance(ReadBackFormat.RECONCILE_CHANCE),
            ownValidator = prng.chance(ReadBackFormat.OWN_VALIDATOR_CHANCE),
            migrated = prng.chance(ReadBackFormat.MIGRATION_CHANCE),
        })
    end
    local world = createMemoryWorld()

    -- One build of the game on one server: its slices, and one operation per slice that applies
    -- a change.
    local function build(jobId: string, last: boolean)
        local store = createStore({ services = world.server(jobId), storeName = "readback" })
        local slices: { [string]: KuraTypes.Slice<Value> } = {}
        local operations: { [string]: KuraTypes.Operation<ReadBackTypes.Change, nil, Value> } = {}
        for _, shape in shapes do
            local slice = store.slice<<Value>>({
                key = shape.key,
                default = shape.default,
                reconcile = if shape.reconcile then true else nil,
                validate = if shape.ownValidator then anyTable else nil,
                migrations = if last and shape.migrated then { { up = migrateUp } } else nil,
            })
            slices[shape.key] = slice
            operations[shape.key] = slice.operation({
                name = `ReadBack.{shape.key}`,
                run = function(data: Value, change: ReadBackTypes.Change): (Value?, nil)
                    return applyChange(data, change), nil
                end,
            })
        end
        return store, slices, operations
    end

    local first, slices, operations = build("job-a", false)
    local loaded = first.loadAsync(USER)
    if not loaded.ok then
        error(`seed {seed}: the first load was refused with {loaded.reason}`, 0)
    end
    -- What the game holds now, by slice: the model every read is compared with.
    local model: { [string]: unknown } = {}
    for _, shape in shapes do
        model[shape.key] = first.read(USER, slices[shape.key])
    end
    local applied: { ReadBackTypes.Applied } = {}
    for _ = 1, prng.integer(ReadBackFormat.MIN_CHANGES, ReadBackFormat.MAX_CHANGES) do
        local shape = shapes[prng.integer(1, #shapes)]
        local key = shape.key
        local change = pickChange(prng, model[key])
        local through: "operation" | "update" = if prng.chance(ReadBackFormat.OPERATION_CHANCE)
            then "operation"
            else "update"
        local kept: boolean
        if through == "operation" then
            kept = first.apply(USER, operations[key], change).ok
        else
            kept = slices[key].update(USER, function(data: Value): Value?
                return applyChange(data, change)
            end).ok
        end
        table.insert(applied, { slice = key, change = change, through = through, kept = kept })
        if kept then
            model[key] = applyChange(model[key], change)
        end
        local difference = findDifference(model[key], first.read(USER, slices[key]))
        if difference ~= nil then
            return { seed = seed, slice = key, difference = `in memory: {difference}`, shape = shape, applied = applied }
        end
        if prng.chance(ReadBackFormat.SAVE_CHANCE) then
            first.saveAsync(USER)
        end
    end
    local released = first.releaseAsync(loaded.value)
    if released ~= "Saved" then
        error(`seed {seed}: the release answered {released}`, 0)
    end

    local second, again = build("job-b", true)
    local reloaded = second.loadAsync(USER)
    if not reloaded.ok then
        -- What the game wrote does not load: the worst breach, a player locked out.
        local warned = world.warnings[#world.warnings] or ""
        return {
            seed = seed,
            slice = string.match(warned, 'slice "([^"]+)"') or "?",
            difference = `the load was refused with {reloaded.reason}: {warned}`,
            shape = shapes[1],
            applied = applied,
        }
    end
    for _, shape in shapes do
        local expected = expectedLoad(model[shape.key], shape)
        local difference = findDifference(expected, second.read(USER, again[shape.key]))
        if difference ~= nil then
            return { seed = seed, slice = shape.key, difference = difference, shape = shape, applied = applied }
        end
    end
    second.releaseAsync(reloaded.value)
    return nil
end

return runReadBack
