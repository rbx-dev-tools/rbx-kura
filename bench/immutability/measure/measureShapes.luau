-- What each option produces on the inventory, for every operation: the tables the new value holds
-- that the old one did not (exact, by identity), the items an identity observer sees changed, and
-- the drafts option C made. It does not depend on the runtime: the engine and Lune must agree.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectTables = require("./collectTables")
local countChanged = require("./countChanged")
local createRunners = require("./createRunners")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local draftOps = require("../styles/draftOps")
local findTargets = require("../fixtures/findTargets")
local makeInventory = require("../fixtures/makeInventory")
local manualOps = require("../styles/manualOps")
local mutableOps = require("../styles/mutableOps")

local function measureShapes(task: number): { ImmutTypes.ShapeRecord }
    local inventory = makeInventory(ImmutFormat.SEED, ImmutFormat.INVENTORY_SIZE)
    deepFreeze(inventory)
    local targets = findTargets(inventory)
    local oldTables: { [unknown]: boolean } = {}
    collectTables(inventory, {}, oldTables)

    local records: { ImmutTypes.ShapeRecord } = {}
    for _, name in ImmutFormat.OPERATIONS do
        -- the operation names are the keys of each style
        local runners = createRunners((manualOps :: any)[name], (mutableOps :: any)[name], (draftOps :: any)[name])
        local kept: { [string]: number } = {}
        local seen: { [string]: number } = {}
        local stats: ImmutTypes.Stats = { transient = 0 }
        for _, option in ImmutFormat.SHAPE_OPTIONS do
            local new = runners[option](inventory, targets, if option == "C" then stats else { transient = 0 })
            local made: { [unknown]: boolean } = {}
            collectTables(new, oldTables, made)
            local count = 0
            for _ in made do
                count += 1
            end
            kept[option] = count
            seen[option] = countChanged(inventory, new)
        end
        assert(kept.A == kept.C and seen.A == seen.C, `options A and C disagree on {name}`)
        local record: ImmutTypes.ShapeRecord = {
            kind = "shape",
            task = task,
            operation = name,
            kept = kept,
            seen = seen,
            drafts = stats.transient,
        }
        table.insert(records, record)
    end
    return records
end

return measureShapes
