-- Runs every measure of the immutability study and returns the report, in Markdown
-- (docs/immutability.md explains the method). `rounds` sets the number of timed rounds.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectTables = require("./collectTables")
local countChanged = require("./countChanged")
local createCachedTotals = require("./createCachedTotals")
local createRunners = require("./createRunners")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local draftOps = require("../styles/draftOps")
local findTargets = require("../fixtures/findTargets")
local inventoryTotals = require("./inventoryTotals")
local makeInventory = require("../fixtures/makeInventory")
local makeQuests = require("../fixtures/makeQuests")
local manualOps = require("../styles/manualOps")
local mutableOps = require("../styles/mutableOps")
local smallOps = require("../styles/smallOps")
local timeRuns = require("./timeRuns")

type Inventory = ImmutTypes.Inventory

local OPTIONS = { "A", "A-nofreeze", "B", "B-origin", "B-noshare", "C" }
local OPERATIONS = { "wear", "addBonus", "addEnchantment", "stack", "split", "move", "remove", "add", "repairAll" }

local function count(set: { [unknown]: boolean }): number
    local total = 0
    for _ in set do
        total += 1
    end
    return total
end

local function format(timing: ImmutTypes.Timing): string
    return string.format("%.1f", timing.median)
end

local function runStudy(rounds: number): { string }
    local lines: { string } = {}
    local function say(text: string)
        table.insert(lines, text)
    end

    local built = os.clock()
    local inventory = makeInventory(ImmutFormat.SEED, ImmutFormat.INVENTORY_SIZE)
    local built2 = os.clock()
    local loadCopy = os.clock()
    deepFreeze(inventory)
    local frozenIn = os.clock() - loadCopy
    local targets = findTargets(inventory)
    local oldTables: { [unknown]: boolean } = {}
    collectTables(inventory, {}, oldTables)
    local tableCount = count(oldTables)

    say(`Luau: {_VERSION}; rounds: {rounds}; inventory: {#inventory.items} items, {tableCount} tables`)
    say(
        `Built in {string.format("%.1f", (built2 - built) * 1e3)} ms; first deep freeze (load) in `
            .. `{string.format("%.2f", frozenIn * 1e3)} ms`
    )
    say("")

    -- 1. What each option produces: tables made and kept, items an identity observer sees changed,
    -- drafts made (C). Option B also makes and drops one deep copy of every table of the slice.
    say("## Shape of the new value (inventory of 2 000 items)")
    say("")
    say(
        "| operation | new tables kept: A, C / B-origin / B / B-noshare | items seen changed: A, C / B-origin / B "
            .. "/ B-noshare | drafts made (C) |"
    )
    say("|---|---|---|---|")
    for _, name in OPERATIONS do
        local runners = createRunners(
            (manualOps :: any)[name], -- the operation names are the keys of each style
            (mutableOps :: any)[name],
            (draftOps :: any)[name]
        )
        local kept: { [string]: number } = {}
        local seen: { [string]: number } = {}
        local stats: ImmutTypes.Stats = { transient = 0 }
        for _, option in OPTIONS do
            local new = runners[option](inventory, targets, if option == "C" then stats else { transient = 0 })
            local made: { [unknown]: boolean } = {}
            collectTables(new, oldTables, made)
            kept[option] = count(made)
            seen[option] = countChanged(inventory, new)
        end
        assert(kept.A == kept.C and seen.A == seen.C, `options A and C disagree on {name}`)
        local function four(by: { [string]: number }): string
            return `{by.A} / {by["B-origin"]} / {by.B} / {by["B-noshare"]}`
        end
        say(`| {name} | {four(kept)} | {four(seen)} | {stats.transient} |`)
    end
    say("")

    -- 2. Time of one operation, by option.
    say("## Time of one operation, microseconds (median of the rounds)")
    say("")
    say("| slice, operation | " .. table.concat(OPTIONS, " | ") .. " |")
    say("|---|" .. string.rep("---|", #OPTIONS))

    local coins: ImmutTypes.Coins = { balance = 100 }
    deepFreeze(coins)
    local coinRunners = createRunners(smallOps.earnManual, smallOps.earnMutable, smallOps.earnMutable)
    local cells: { string } = {}
    for _, option in OPTIONS do
        table.insert(cells, format(timeRuns(coinRunners[option], coins, targets, ImmutFormat.BATCH_SMALL, rounds)))
    end
    say("| coins, earn | " .. table.concat(cells, " | ") .. " |")

    local quests = makeQuests(ImmutFormat.SEED, ImmutFormat.QUEST_COUNT)
    deepFreeze(quests)
    local questRunners = createRunners(smallOps.progressManual, smallOps.progressMutable, smallOps.progressMutable)
    cells = {}
    for _, option in OPTIONS do
        table.insert(cells, format(timeRuns(questRunners[option], quests, targets, ImmutFormat.BATCH_SMALL, rounds)))
    end
    say("| quests (50), progress one | " .. table.concat(cells, " | ") .. " |")

    for _, name in OPERATIONS do
        local runners = createRunners((manualOps :: any)[name], (mutableOps :: any)[name], (draftOps :: any)[name])
        local batch = if name == "repairAll" then ImmutFormat.BATCH_BULK else ImmutFormat.BATCH_BIG
        cells = {}
        for _, option in OPTIONS do
            table.insert(cells, format(timeRuns(runners[option], inventory, targets, batch, rounds)))
        end
        say(`| inventory (2 000), {name} | ` .. table.concat(cells, " | ") .. " |")
    end
    say("")

    -- 3. What compares values afterwards, on the inventory.
    say("## Comparisons after the operation, microseconds (median)")
    say("")
    local worn = createRunners(manualOps.wear, mutableOps.wear, draftOps.wear).A(inventory, targets, { transient = 0 })
    local function constant(run: () -> ()): ImmutTypes.Runner<Inventory>
        return function(old: Inventory, _targets: ImmutTypes.Targets, _stats: ImmutTypes.Stats): Inventory
            run()
            return old
        end
    end
    local full = timeRuns(
        constant(function()
            inventoryTotals(inventory)
            inventoryTotals(worn)
        end),
        inventory,
        targets,
        ImmutFormat.BATCH_BIG,
        rounds
    )
    local cached = createCachedTotals()
    cached(inventory)
    local cachedTime = timeRuns(
        constant(function()
            cached(inventory)
            cached(createRunners(manualOps.wear, mutableOps.wear, draftOps.wear)["A-nofreeze"](inventory, targets, {
                transient = 0,
            }))
        end),
        inventory,
        targets,
        ImmutFormat.BATCH_BIG,
        rounds
    )
    local wearOnly = timeRuns(
        createRunners(manualOps.wear, mutableOps.wear, draftOps.wear)["A-nofreeze"],
        inventory,
        targets,
        ImmutFormat.BATCH_BIG,
        rounds
    )
    local observe = timeRuns(
        constant(function()
            countChanged(inventory, worn)
        end),
        inventory,
        targets,
        ImmutFormat.BATCH_BIG,
        rounds
    )
    say("| comparison | time |")
    say("|---|---|")
    say(`| totals and uniques, full pass on old and new (today) | {format(full)} |`)
    say(
        `| materials total cached per item, old and new, after a wear (cache cost only: `
            .. `{format(cachedTime)} minus a wear {format(wearOnly)}) | `
            .. `{string.format("%.1f", cachedTime.median - wearOnly.median)} |`
    )
    say(`| identity diff of the 2 000 slots (an observer, a store) | {format(observe)} |`)
    say("")
    return lines
end

return runStudy
