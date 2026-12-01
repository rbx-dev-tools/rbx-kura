-- Constants of the Studio test layer (docs/studio.md).
return table.freeze({
    -- The prefix of the store names of the test game, and its data version.
    GAME = "st",
    DATA_VERSION = 1,
    -- What a new profile starts with in Studio (the slice's `studio` value).
    STUDIO_COINS = 10000,
    -- Every line the harness prints starts with this.
    LOG_PREFIX = "[studio-tests]",
    -- A run id, then "-" and the scenario, must keep every store name under 50 characters.
    MAX_RUN_ID_LENGTH = 12,
    -- Waits of the phases, in seconds.
    POLL_SECONDS = 0.25,
    LOAD_SECONDS = 45,
    RELEASE_SECONDS = 45,
    -- How long a write waits before it is sent in the slow scenarios. A client leaving a Studio
    -- playtest takes about 10 s to be removed from the server (requirements, section 0), so a
    -- write that overlaps a departure must last longer than that, and shorter than the 20 s after
    -- which the library cuts a call (SessionFormat.CALL_TIMEOUT_SECONDS).
    SLOW_SECONDS = 15,
    CLOSE_SLOW_SECONDS = 1,
    -- What the BindToClose observer allows itself: under the 30 seconds Roblox gives.
    CLOSE_SECONDS = 28,
    -- A player arriving on another server finds the record free: the load must not wait for a
    -- holder to let go.
    ARRIVAL_SECONDS = 5,
    -- The marker of server-only data the client must never see.
    SECRET_PREFIX = "secret-",
    -- Where the runner's sink listens for what a closing server sends (`lune run studio -- sink`).
    SINK_PORT = 34877,
    -- How long `lune run studio -- verdict` waits for a closing server to send its verdict.
    SINK_WAIT_SECONDS = 45,
    -- Where the harness lives in the place, as the eval calls reach it.
    LIVE_PATH = "game:GetService('ServerStorage').bench.studio.live",
    CLIENT_SCAN_PATH = "game:GetService('ReplicatedStorage').StudioClient.scanClientView",
    EDIT_PATH = "game:GetService('ServerStorage').bench.studio.place.editTools",
})
