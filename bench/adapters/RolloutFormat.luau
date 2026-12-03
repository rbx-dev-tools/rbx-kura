-- Constants of the rollout key of the bench (`createRolloutSwitch`, `rollOutCore`).
return table.freeze({
    STORE_KIND = "rollout",
    KEY = "rollout",
    POLL_SECONDS = 30,
    RETRY_SECONDS = 5,
    STALE_SECONDS = 120,
})
