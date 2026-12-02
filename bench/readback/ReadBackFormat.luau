-- Constants of the property "what I write, I read back" (`runReadBack`).
return table.freeze({
    -- Seeds `lune run spec` runs: about half a second, and past seed 259, the array a deep fill mixed.
    SPEC_RUNS = 300,
    -- Seeds `lune run readback` runs by default, for the background sweep (about 30 s).
    SWEEP_RUNS = 20000,
    -- Slices of one run, changes of one run.
    MIN_SLICES = 1,
    MAX_SLICES = 3,
    MIN_CHANGES = 4,
    MAX_CHANGES = 30,
    -- How deep a default nests tables, and how many fields a table of the default holds.
    MAX_DEPTH = 3,
    MAX_FIELDS = 4,
    -- Chances, per slice and per change.
    RECONCILE_CHANCE = 0.35,
    OWN_VALIDATOR_CHANCE = 0.6,
    MIGRATION_CHANCE = 0.3,
    OPERATION_CHANCE = 0.5,
    SAVE_CHANCE = 0.15,
    -- The field a migration step of a run adds, and the value it holds.
    MIGRATED_FIELD = "migratedTo",
    MIGRATED_VALUE = 2,
})
