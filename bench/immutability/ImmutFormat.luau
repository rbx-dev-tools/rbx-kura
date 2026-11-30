-- Constants of the immutability study (docs/immutability.md), shared by the pass in Lune and the
-- suite on the real engine, so the two sets of numbers measure the same thing.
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

-- The operations on the inventory, in the order of the tables.
ImmutFormat.OPERATIONS = {
    "wear",
    "addBonus",
    "addEnchantment",
    "stack",
    "split",
    "move",
    "remove",
    "add",
    "repairAll",
}

-- The options that are timed, in the order of the columns: each one with the production freeze
-- and without it.
ImmutFormat.TIMED_OPTIONS = { "A", "A-nofreeze", "B-origin", "B-origin-nofreeze", "B", "B-nofreeze", "C", "C-nofreeze" }

-- The options whose shape is counted. B-noshare (every table new) is only shown there.
ImmutFormat.SHAPE_OPTIONS = { "A", "B-origin", "B", "B-noshare", "C" }

-- A measure is timed in rounds. A round runs the operation `batch` times in a row from the same
-- old value; the batch is chosen once per measure so that a round lasts about ROUND_SECONDS on the
-- first variant, and the same batch is used for every variant.
ImmutFormat.ROUNDS = 21
ImmutFormat.QUICK_ROUNDS = 3
ImmutFormat.ROUND_SECONDS = 0.02
ImmutFormat.MAX_BATCH = 100000
-- Untimed rounds before the timed ones, for each variant.
ImmutFormat.WARMUP_ROUNDS = 2

-- The loop that tells whether native code generation took effect: this many iterations, timed
-- this many times.
ImmutFormat.SPIN_COUNT = 2000000
ImmutFormat.SPIN_ROUNDS = 5
-- Below this ratio of the plain loop's time to the native one, native code is taken as absent.
ImmutFormat.NATIVE_RATIO = 1.3

-- What a printed line starts with when it is a record of the study. The rest is its JSON.
ImmutFormat.RECORD_PREFIX = "IMMUTABILITY-RECORD "

-- No measure starts later than this into a task, which Open Cloud stops at 300 seconds.
ImmutFormat.TASK_DEADLINE_SECONDS = 230

-- What marks a results file, so the report finds it in a downloaded folder.
ImmutFormat.SUITE_LUNE = "immutability-lune"
ImmutFormat.SUITE_ENGINE = "immutability-engine"

-- Where the Lune pass, a run on the engine, its place and the report land.
ImmutFormat.OUT = "bench-out/immutability"

-- The report is written into the document between these two lines.
ImmutFormat.DOC = "docs/immutability.md"
ImmutFormat.DOC_BEGIN = "<!-- engine-results:begin -->"
ImmutFormat.DOC_END = "<!-- engine-results:end -->"

-- The run on the engine: this many Luau execution tasks, one after the other, each on a server of
-- its own, so the report can say how far two servers differ.
ImmutFormat.ENGINE_TASKS = 2
ImmutFormat.TASK_SOURCE = "bench/cloud/task/immutability.luau"
-- The modules the task requires. The place holds them and every module they require, twice: as
-- they are, under `ServerStorage.immutability.plain`, and with `--!native` as their first line,
-- under `ServerStorage.immutability.native`.
ImmutFormat.ENGINE_ENTRIES = {
    "bench/immutability/measure/runStudy.luau",
    "bench/immutability/measure/buildPlan.luau",
    "bench/immutability/measure/timeRound.luau",
    "bench/immutability/measure/spinProbe.luau",
    "bench/immutability/semantics/observeSemantics.luau",
}
ImmutFormat.NATIVE_DIRECTIVE = "--!native"

return ImmutFormat
