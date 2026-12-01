-- Builds the slices of the study (seeded, so every variant and every runtime builds the same
-- ones), freezes them as the library holds them, and lists every timed measure over them in a
-- fixed order: coins and quests, the nine operations on the inventory, then what compares values
-- afterwards. Each measure's `run` is made here, so it is compiled as this module is.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectTables = require("./collectTables")
local countChanged = require("./countChanged")
local createRunners = require("./createRunners")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local draftOps = require("../styles/draftOps")
local findTargets = require("../fixtures/findTargets")
local inventoryTotals = require("./inventoryTotals")
local makeInventory = require("../fixtures/makeInventory")
local makeQuests = require("../fixtures/makeQuests")
local manualOps = require("../styles/manualOps")
local mutableOps = require("../styles/mutableOps")
local perItem = require("../../../src/core/slices/perItem")
local smallOps = require("../styles/smallOps")

type Inventory = ImmutTypes.Inventory

local function buildPlan(): ImmutTypes.Plan
    local measures: { ImmutTypes.Measure } = {}
    local stats: ImmutTypes.Stats = { transient = 0 }
    local function add<T>(
        group: string,
        row: string,
        runners: createRunners.OptionRunners<T>,
        old: T,
        targets: ImmutTypes.Targets
    )
        for _, option in ImmutFormat.TIMED_OPTIONS do
            local runner = runners[option]
            table.insert(measures, {
                group = group,
                row = row,
                option = option,
                run = function()
                    runner(old, targets, stats)
                end,
            })
        end
    end

    local started = os.clock()
    local inventory = makeInventory(ImmutFormat.SEED, ImmutFormat.INVENTORY_SIZE)
    local built = os.clock()
    deepFreeze(inventory)
    local frozen = os.clock()
    local targets = findTargets(inventory)
    local tables: { [unknown]: boolean } = {}
    collectTables(inventory, {}, tables)
    local tableCount = 0
    for _ in tables do
        tableCount += 1
    end

    local coins: ImmutTypes.Coins = { balance = 100 }
    deepFreeze(coins)
    add(
        "small",
        "coins, earn",
        createRunners(smallOps.earnManual, smallOps.earnMutable, smallOps.earnMutable),
        coins,
        targets
    )
    local quests = makeQuests(ImmutFormat.SEED, ImmutFormat.QUEST_COUNT)
    deepFreeze(quests)
    local questRunners = createRunners(smallOps.progressManual, smallOps.progressMutable, smallOps.progressMutable)
    add("small", "quests (50), progress one", questRunners, quests, targets)

    for _, name in ImmutFormat.OPERATIONS do
        -- the operation names are the keys of each style
        local runners = createRunners((manualOps :: any)[name], (mutableOps :: any)[name], (draftOps :: any)[name])
        add("inventory", `inventory (2 000), {name}`, runners, inventory, targets)
    end

    local wear = createRunners(manualOps.wear, mutableOps.wear, draftOps.wear)["A-nofreeze"]
    local worn: Inventory = wear(inventory, targets, stats)
    -- The materials total as a game declares it with the library's `perItem`, cached per item table.
    local cached = perItem(function(data: Inventory): { ImmutTypes.Item }
        return data.items
    end, function(item: ImmutTypes.Item): number
        return if string.sub(item.kind, 1, 9) == "material-" then item.count else 0
    end)
    cached(inventory)
    local function compare(row: string, run: () -> ())
        table.insert(measures, { group = "compare", row = row, option = "-", run = run })
    end
    compare("totals and uniques, full pass on old and new (today)", function()
        inventoryTotals(inventory)
        inventoryTotals(worn)
    end)
    compare("a wear (A-nofreeze), then the materials total cached per item on old and new", function()
        cached(inventory)
        cached(wear(inventory, targets, stats))
    end)
    compare("a wear (A-nofreeze) alone", function()
        wear(inventory, targets, stats)
    end)
    compare("identity diff of the 2 000 slots (an observer, a store)", function()
        countChanged(inventory, worn)
    end)

    return {
        items = #inventory.items,
        tables = tableCount,
        buildMs = (built - started) * 1e3,
        freezeMs = (frozen - built) * 1e3,
        measures = measures,
    }
end

return buildPlan
