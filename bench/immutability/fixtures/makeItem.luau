-- One realistic item of a kind, drawn from a seeded source: a stackable, a tool with durability,
-- equipment with bonuses and enchantments, or a big item with a long list of modifiers.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local SimTypes = require("../../sim/SimTypes")

local STATS = { "attack", "defense", "speed", "luck", "crit", "regen" }
local ENCHANTMENTS = { "sharpness", "fire", "frost", "mending", "haste", "fortune", "thorns" }
local SOURCES = { "chest", "shop", "craft", "trade", "quest", "drop" }

local function makeItem(prng: SimTypes.Prng, index: number): ImmutTypes.Item
    local roll = prng.integer(0, 999)
    local item: ImmutTypes.Item = {
        id = `item-{index}`,
        kind = "stackable",
        count = 1,
        enchantments = {},
        bonuses = {},
        modifiers = {},
        createdAt = 1700000000 + index * 37,
        origin = { source = SOURCES[prng.integer(1, #SOURCES)], place = `zone-{prng.integer(1, 12)}` },
    }
    if roll < ImmutFormat.MIX_STACKABLE then
        item.kind = `material-{prng.integer(1, 40)}`
        item.count = prng.integer(2, 99)
        return item
    end
    if roll < ImmutFormat.MIX_STACKABLE + ImmutFormat.MIX_TOOL then
        item.kind = `tool-{prng.integer(1, 15)}`
        local most = prng.integer(50, 500)
        item.maxDurability = most
        item.durability = if prng.chance(ImmutFormat.WORN_CHANCE) then prng.integer(1, most - 1) else most
        return item
    end
    local big = roll >= ImmutFormat.MIX_STACKABLE + ImmutFormat.MIX_TOOL + ImmutFormat.MIX_EQUIPMENT
    item.kind = if big then `relic-{prng.integer(1, 5)}` else `gear-{prng.integer(1, 30)}`
    for _ = 1, prng.integer(1, 4) do
        item.bonuses[STATS[prng.integer(1, #STATS)]] = prng.integer(1, 20)
    end
    for _ = 1, prng.integer(if big then 4 else 0, if big then 8 else 3) do
        table.insert(
            item.enchantments,
            { name = ENCHANTMENTS[prng.integer(1, #ENCHANTMENTS)], level = prng.integer(1, 5) }
        )
    end
    for _ = 1, if big then prng.integer(20, 40) else prng.integer(0, 2) do
        table.insert(item.modifiers, {
            stat = STATS[prng.integer(1, #STATS)],
            amount = prng.integer(1, 100) / 10,
            source = SOURCES[prng.integer(1, #SOURCES)],
        })
    end
    return item
end

return makeItem
