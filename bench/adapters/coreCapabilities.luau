-- The capabilities of the adapter of the core (docs/bench.md, "The adapter interface"): the
-- `unlocked` mode moves no value.
local function coreCapabilities(unlocked: boolean): { [string]: boolean }
    if unlocked then
        return { schema = true, view = true }
    end
    return {
        schema = true,
        transfers = true,
        teleport = true,
        restart = true,
        transactions = true,
        drops = true,
        sweep = true,
        view = true,
        records = true,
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
