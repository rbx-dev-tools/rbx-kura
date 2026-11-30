-- Types of the immutability study (docs/immutability.md): the realistic slices it measures, the
-- operations written in each style, and what a measure gives back.

export type Enchantment = { name: string, level: number }

-- An item is never a bare number: a table with several fields and nested tables, as a real game
-- stores it. A stackable has `count`; a tool has `durability`; equipment has bonuses and
-- enchantments; a few big items carry long modifier lists.
export type Item = {
    id: string,
    kind: string,
    count: number,
    durability: number?,
    maxDurability: number?,
    enchantments: { Enchantment },
    bonuses: { [string]: number },
    modifiers: { { stat: string, amount: number, source: string } },
    createdAt: number,
    origin: { source: string, place: string },
}

export type Inventory = { items: { Item }, nextId: number }

export type Quest = { progress: number, goal: number, done: boolean, claimed: boolean, rewards: { [string]: number } }
export type Quests = { [string]: Quest }

export type Coins = { balance: number }

-- Where the operations act, chosen once per inventory so every style works on the same items.
export type Targets = {
    tool: number, -- a worn tool
    equipment: number, -- an item with bonuses and enchantments
    stack: number, -- a stackable with count >= 2
    other: number, -- a second slot, for a move
    last: number, -- the slot `remove` takes out
}

-- An operation's run in the library's shape, without the result: the old value in, the new value
-- out. A style is a set of these, one per operation of the study.
export type Run<T> = (data: T, targets: Targets) -> T

-- An operation written in the mutable style: it changes the value it is given, in place.
export type Mutate<T> = (data: T, targets: Targets) -> ()

export type InventoryOps<F> = {
    wear: F,
    addBonus: F,
    addEnchantment: F,
    stack: F,
    split: F,
    move: F,
    remove: F,
    add: F,
    repairAll: F,
}

-- How an option turns an old value into a new one: given the old (frozen) value and the targets,
-- returns the new value. `transient` counts the tables the option made and dropped (the deep copy
-- of option B, the proxies of option C).
export type Runner<T> = (old: T, targets: Targets, stats: Stats) -> T

export type Stats = { transient: number }

export type Timing = { median: number, low: number, high: number }

return nil
