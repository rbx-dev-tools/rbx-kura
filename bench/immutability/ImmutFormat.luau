-- Constants of the immutability study (docs/immutability.md).
local ImmutFormat = {}

-- The sizes the owner asked for: a small slice (coins), a medium one (50 quests) and a big
-- inventory of 2 000 realistic items.
ImmutFormat.INVENTORY_SIZE = 2000
ImmutFormat.QUEST_COUNT = 50

-- The mix of items, in parts of a thousand: stackables, tools, equipment, big items.
ImmutFormat.MIX_STACKABLE = 450
ImmutFormat.MIX_TOOL = 300
ImmutFormat.MIX_EQUIPMENT = 230 -- the rest, 20, are big items

-- Half the tools are worn, so a repair of every tool changes about 300 items and leaves the rest.
ImmutFormat.WORN_CHANCE = 0.5

ImmutFormat.SEED = 1234

-- A measure runs `batch` operations in a row, `rounds` times, and keeps the median of the rounds,
-- in microseconds per operation.
ImmutFormat.ROUNDS = 15
ImmutFormat.BATCH_SMALL = 2000
ImmutFormat.BATCH_BIG = 40
ImmutFormat.BATCH_BULK = 8

-- The quick pass of the specs: enough to see an order of magnitude, nothing more.
ImmutFormat.QUICK_ROUNDS = 3

return ImmutFormat
