-- The capabilities of the adapter of the core (docs/bench.md, "The adapter interface").
local function coreCapabilities(): { [string]: boolean }
    return {
        schema = true,
        transfers = true,
        teleport = true,
        restart = true,
        transactions = true,
        drops = true,
        sweep = true,
        view = true,
        twoStep = true,
        awayTime = true,
        erasure = true,
        refunds = true,
        orders = true,
        restore = true,
        repair = true,
        shared = true,
        freshOnJoin = true,
    }
end

return coreCapabilities
