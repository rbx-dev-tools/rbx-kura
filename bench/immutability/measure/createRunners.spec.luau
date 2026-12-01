local ImmutTypes = require("../ImmutTypes")
local SpecTypes = require("../../spec/SpecTypes")
local createRunners = require("./createRunners")
local deepCopy = require("../../../src/libraries/deepCopy")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local draftOps = require("../styles/draftOps")
local findTargets = require("../fixtures/findTargets")
local makeInventory = require("../fixtures/makeInventory")
local manualOps = require("../styles/manualOps")
local mutableOps = require("../styles/mutableOps")

type Inventory = ImmutTypes.Inventory

local OPERATIONS = { "wear", "addBonus", "addEnchantment", "stack", "split", "move", "remove", "add", "repairAll" }
local OPTIONS = {
    "A",
    "A-nofreeze",
    "B",
    "B-nofreeze",
    "B-origin",
    "B-origin-nofreeze",
    "B-noshare",
    "B-noshare-nofreeze",
    "C",
    "C-nofreeze",
}

return function(spec: SpecTypes.Spec)
    spec.test("every option gives the value the operation means, and leaves the old one as it was", function(expect)
        local inventory = makeInventory(99, 200)
        local pristine = deepCopy(inventory)
        deepFreeze(inventory)
        local targets = findTargets(inventory)
        for _, name in OPERATIONS do
            local reference = deepCopy(inventory) :: Inventory
            ((mutableOps :: any)[name] :: ImmutTypes.Mutate<Inventory>)(reference, targets)
            local runners = createRunners((manualOps :: any)[name], (mutableOps :: any)[name], (draftOps :: any)[name])
            for _, option in OPTIONS do
                local new = runners[option](inventory, targets, { transient = 0 })
                expect.equal(new, reference, `{name} by {option}`)
            end
        end
        expect.equal(inventory, pristine, "old value")
    end)

    spec.test("A, B-origin and C keep every untouched item; B-noshare keeps none", function(expect)
        local inventory = makeInventory(99, 200)
        deepFreeze(inventory)
        local targets = findTargets(inventory)
        local runners = createRunners(manualOps.wear, mutableOps.wear, draftOps.wear)
        for _, option in { "A", "B", "B-origin", "C" } do
            local new = runners[option](inventory, targets, { transient = 0 })
            for index, item in new.items do
                if index ~= targets.tool then
                    expect.truthy(item == inventory.items[index], `{option} keeps item {index}`)
                end
            end
            expect.truthy(new.items[targets.tool] ~= inventory.items[targets.tool], `{option} changes the tool`)
        end
        local copied = runners["B-noshare"](inventory, targets, { transient = 0 })
        expect.truthy(copied.items[1] ~= inventory.items[1], "B-noshare makes every item new")
    end)

    spec.test("a removal keeps the shifted items' identity in A, B-origin and C, not in positional B", function(expect)
        local inventory = makeInventory(99, 200)
        deepFreeze(inventory)
        local targets = findTargets(inventory)
        local runners = createRunners(manualOps.remove, mutableOps.remove, draftOps.remove)
        for _, option in { "A", "B-origin", "C" } do
            local new = runners[option](inventory, targets, { transient = 0 })
            expect.truthy(
                new.items[targets.last] == inventory.items[targets.last + 1],
                `{option} shares the shifted item`
            )
        end
        local positional = runners.B(inventory, targets, { transient = 0 })
        expect.truthy(positional.items[targets.last] ~= inventory.items[targets.last + 1], "positional B copies it")
    end)

    spec.test("an operation that changes nothing gives the old value itself", function(expect)
        local inventory = makeInventory(99, 50)
        deepFreeze(inventory)
        local targets = findTargets(inventory)
        local runners = createRunners(manualOps.repairAll, mutableOps.repairAll, draftOps.repairAll)
        local repaired = runners.A(inventory, targets, { transient = 0 })
        for _, option in { "A", "B", "B-origin", "C" } do
            expect.truthy(runners[option](repaired, targets, { transient = 0 }) == repaired, option)
        end
    end)
end
