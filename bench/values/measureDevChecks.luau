-- What the writing modes and the development checks cost per operation on the realistic inventory
-- of the immutability study (2,000 items, docs/immutability.md), through a whole instance on a
-- live server of the memory world: `apply` of one operation, and the save that follows a batch of
-- them, divided by the batch. The operation wears a tool, written as a clone along its path (clone
-- mode) or as a change in place (copy mode). The slice declares the study's totals, the materials
-- through `perItem` and the relics as uniques, and a validator that accepts everything, so the
-- figures are those of the library and not of a validator inferred from 2,000 items.
local ImmutTypes = require("../immutability/ImmutTypes")
local ValuesTypes = require("./ValuesTypes")
local findTargets = require("../immutability/fixtures/findTargets")
local makeInventory = require("../immutability/fixtures/makeInventory")
local manualOps = require("../immutability/styles/manualOps")
local mutableOps = require("../immutability/styles/mutableOps")
local perItem = require("../../src/core/slices/perItem")
local startInstance = require("../spec/startInstance")

type Inventory = ImmutTypes.Inventory

local USER = 1234567890
local ITEMS = 2000
local BATCH = 20

local CONFIGURATIONS: { { name: string, options: { [string]: unknown } } } = {
    { name = "clone, no check", options = { writes = "clone", detectYields = false } },
    { name = "clone, yield check (the default)", options = { writes = "clone" } },
    { name = "clone, yield check and double run", options = { writes = "clone", doubleRun = true } },
    { name = "clone, yield check and replay", options = { writes = "clone", replayCheck = true } },
    {
        name = "clone, every check (Studio and tests)",
        options = { writes = "clone", doubleRun = true, replayCheck = true },
    },
    { name = "copy, no check", options = { writes = "copy", detectYields = false } },
    {
        name = "copy, every check (Studio and tests)",
        options = { writes = "copy", doubleRun = true, replayCheck = true },
    },
}

local function measureOne(name: string, options: { [string]: unknown }, rounds: number): ValuesTypes.DevCheckRow
    local started = startInstance("live", options)
    local playerData = started.playerData
    local inventory = makeInventory(1, ITEMS)
    local targets = findTargets(inventory)
    local slice = playerData.slice({
        key = "inventory",
        default = inventory,
        maxBytes = 4000000,
        validate = function(_: unknown): boolean
            return true
        end,
        totals = {
            materials = perItem(function(data: Inventory): { ImmutTypes.Item }
                return data.items
            end, function(item: ImmutTypes.Item): number
                return if string.sub(item.kind, 1, 9) == "material-" then item.count else 0
            end),
        },
        uniques = function(data: Inventory): { [string]: boolean }
            local relics: { [string]: boolean } = {}
            for _, item in data.items do
                if string.sub(item.kind, 1, 6) == "relic-" then
                    relics[item.id] = true
                end
            end
            return relics
        end,
    })
    local wear = playerData.operation({
        name = "Inventory.wear",
        slice = slice,
        run = function(data: Inventory, _: nil): (Inventory?, nil)
            if options.writes == "clone" then
                return manualOps.wear(data, targets), nil
            end
            mutableOps.wear(data, targets)
            return data, nil
        end,
    })
    playerData.loadAsync(USER)
    local applySpent, saveSpent, operations = 0, 0, 0
    for _ = 1, rounds do
        for _ = 1, BATCH do
            local before = os.clock()
            local applied = playerData.apply(USER, wear, nil)
            applySpent += os.clock() - before
            assert(applied.ok, `{name}: the operation was refused`)
            operations += 1
        end
        local before = os.clock()
        playerData.saveAsync(USER)
        saveSpent += os.clock() - before
    end
    assert(#started.world.failures == 0, `{name}: {started.world.failures[1]}`)
    return { name = name, apply = applySpent / operations * 1e6, save = saveSpent / operations * 1e6 }
end

local function measureDevChecks(rounds: number): { ValuesTypes.DevCheckRow }
    local rows: { ValuesTypes.DevCheckRow } = {}
    for _, configuration in CONFIGURATIONS do
        table.insert(rows, measureOne(configuration.name, configuration.options, rounds))
    end
    return rows
end

return measureDevChecks
