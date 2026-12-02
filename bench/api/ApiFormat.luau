-- Constants of the API snapshot (`lune run api`).
return table.freeze({
    -- The file `lune run api -- --write` writes and the spec compares with the code.
    SNAPSHOT = "bench/api/kura.api.txt",
    -- Between the name of a line and what it is: the part before it is the name a removal or a
    -- rename takes away, the part after it may change in a minor version when it only adds.
    SEPARATOR = " :: ",
    -- How many aliases a type may go through before its body (`Kura.Store = KuraTypes.Store`).
    MAX_ALIASES = 6,
})
