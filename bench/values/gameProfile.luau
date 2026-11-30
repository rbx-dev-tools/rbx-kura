-- A player's data as a typical inventory game keeps it, drawn from a seeded random source: a few
-- counters, settings, stats, quests by name, receipts by id, and `itemCount` items, each a record
-- with an id, a kind out of a catalogue, a rarity, a level, experience, enchantments and a flag.
-- The shapes and the proportions are made up to look like the data of such games; the measure
-- that matters is the ratio between two encodings of the same value.
local SimTypes = require("../sim/SimTypes")

local KINDS = {
    "sword",
    "bow",
    "staff",
    "shield",
    "helmet",
    "boots",
    "ring",
    "amulet",
    "potion",
    "scroll",
    "pickaxe",
    "fishing_rod",
}
local RARITIES = { "common", "uncommon", "rare", "epic", "legendary" }
local ENCHANTS = { "sharpness", "fire", "frost", "luck", "speed", "protection" }
local QUESTS = { "tutorial", "first_blood", "fisher", "miner", "explorer", "collector", "boss_1", "boss_2" }
local HEX = "0123456789abcdef"

local function hexId(random: SimTypes.Prng, length: number): string
    local parts = table.create(length)
    for index = 1, length do
        local digit = random.integer(1, 16)
        parts[index] = string.sub(HEX, digit, digit)
    end
    return table.concat(parts)
end

local function gameProfile(random: SimTypes.Prng, itemCount: number): { [string]: unknown }
    local items: { unknown } = table.create(itemCount)
    for index = 1, itemCount do
        local enchants: { [string]: number } = {}
        for _ = 1, random.integer(0, 2) do
            enchants[ENCHANTS[random.integer(1, #ENCHANTS)]] = random.integer(1, 5)
        end
        items[index] = {
            id = hexId(random, 12),
            kind = KINDS[random.integer(1, #KINDS)],
            rarity = RARITIES[math.min(random.integer(1, 8), #RARITIES)],
            level = random.integer(1, 60),
            xp = random.integer(0, 9999),
            enchants = enchants,
            equipped = random.chance(0.05),
        }
    end
    local quests: { [string]: unknown } = {}
    for _, name in QUESTS do
        if random.chance(0.6) then
            quests[name] = { progress = random.integer(0, 100), done = random.chance(0.5) }
        end
    end
    local purchases: { [string]: number } = {}
    for _ = 1, random.integer(0, math.ceil(itemCount / 50)) do
        purchases[hexId(random, 16)] = 1
    end
    return {
        coins = random.integer(0, 2_000_000),
        gems = random.integer(0, 5000),
        level = random.integer(1, 100),
        xp = random.integer(0, 1_000_000),
        playSeconds = random.integer(0, 3_000_000),
        lastLogin = 1_800_000_000 + random.integer(0, 30_000_000),
        settings = { music = random.next(), sounds = random.next(), language = "en", shadows = random.chance(0.5) },
        stats = { kills = random.integer(0, 50000), deaths = random.integer(0, 20000), fish = random.integer(0, 900) },
        quests = quests,
        purchases = purchases,
        items = items,
    }
end

return gameProfile
