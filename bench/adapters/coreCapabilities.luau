-- The capabilities of the adapter of the core (docs/bench.md, "The adapter interface"): the
-- `unlocked` mode moves no value, and the switches and the audit run with the modules only.
local function coreCapabilities(unlocked: boolean, modulesOn: boolean): { [string]: boolean }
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
        passes = true,
        shared = true,
        freshOnJoin = true,
        switches = modulesOn,
        audit = modulesOn,
    }
end

return coreCapabilities
