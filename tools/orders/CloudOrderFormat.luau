-- Constants of the order tool over Open Cloud (design 33.1).
return table.freeze({
    -- The environment variable the API key is read from when no `--api-key` is given.
    ENV_KEY = "ROBLOX_API_KEY",
    -- How many conditional writes a placement sends before it gives up while the entry keeps
    -- changing under it: the servers that hold the record save every few minutes, so a conflict
    -- is rare and two in a row rarer.
    WRITE_TRIES = 5,
    -- The stamp of the tool's writes in `meta.written` (I5): a build name no place version takes,
    -- and the place 0, so a reader of the record sees the write came from outside the game.
    BUILD = "order-tool",
    SERVER = "open-cloud",
    -- Open Cloud names the user ids of an entry as resources.
    USER_PREFIX = "users/",
    -- What a store name and a key may hold: what the naming function writes (N1), and nothing a
    -- URL would need to escape.
    NAME_PATTERN = "^[%w_%-%.]+$",
    -- The sender of an order the command line places when `--by` is not given.
    DEFAULT_BY = "support",
    -- The longest part of an answer of Open Cloud a detail quotes.
    DETAIL_BYTES = 200,
})
