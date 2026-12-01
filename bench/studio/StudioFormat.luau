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
    -- A made-up place id, of no place of the test experience: a teleport there must fail, and
    -- Studio teleports only between places of one experience.
    MISSING_PLACE_ID = 1234567899,
    -- The coins a teleported player carries: the Studio start value (STUDIO_COINS) plus 4242.
    TELEPORT_BALANCE = 14242,
    -- How long a departure waits for `TeleportInitFailed`, and for the player to leave once sent.
    TELEPORT_FAILED_SECONDS = 30,
    TELEPORT_LEAVE_SECONDS = 60,
    -- The marker of server-only data the client must never see.
    SECRET_PREFIX = "secret-",
    -- Where the runner's sink listens for what a closing server sends (`lune run studio -- sink`).
    SINK_HOST = "127.0.0.1",
    SINK_PORT = 34877,
    -- How long `lune run studio -- verdict` waits for a server to send its verdict: a closing
    -- server sends it within the 30 s of its close, an arrival server once Studio has opened the
    -- destination place and the player is in.
    SINK_WAIT_SECONDS = 120,
    -- Where the harness lives in the place, as the eval calls reach it.
    LIVE_PATH = "game:GetService('ServerStorage').bench.studio.live",
    CLIENT_SCAN_PATH = "game:GetService('ReplicatedStorage').StudioClient.scanClientView",
    EDIT_PATH = "game:GetService('ServerStorage').bench.studio.place.editTools",
})
