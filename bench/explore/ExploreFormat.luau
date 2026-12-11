-- Constants of the exploration of a scenario's draws and of shrinking.
return table.freeze({
    -- Runs of one exploration at most, unless `--max-runs` says otherwise. A story of three small
    -- draws takes a few dozen; this bounds a story whose draws sit in a loop.
    MAX_RUNS = 1000,
    -- Choices of one run enumerated at most (sert's default, `maxChoices`); past them every choice
    -- takes its first value.
    MAX_CHOICES = 64,
    -- Runs one shrinking may take.
    SHRINK_MAX_RUNS = 200,
    -- How many times one draw is halved toward the smallest that still fails, after 0 did not.
    SHRINK_HALVINGS = 4,
    -- The first field of a replay token: `v1:<seed>:<draw>,<draw>,...`, each draw in hexadecimal.
    TOKEN_VERSION = "v1",
})
