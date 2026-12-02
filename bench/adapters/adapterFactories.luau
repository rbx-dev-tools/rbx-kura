-- The adapters the bench can run, by the name given on the command line. Each entry builds a fresh
-- adapter; building one reads the library's source, so do it outside any simulated thread.
local AdapterTypes = require("./AdapterTypes")
local createNaiveAdapter = require("./createNaiveAdapter")
local createPlayerDataAdapter = require("./createPlayerDataAdapter")
local createProfileStoreAdapter = require("./createProfileStoreAdapter")

local adapterFactories: { [string]: () -> AdapterTypes.Adapter } = {
    -- The core of this repository, session mode.
    playerdata = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("session", nil, nil, nil)
    end,
    -- The same core in the `unlocked` mode, judged on what that mode states (C3).
    ["playerdata-unlocked"] = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("unlocked", nil, nil, nil)
    end,
    -- The same with values left unfrozen, the default before docs/values.md measured the freeze.
    ["playerdata-unfrozen"] = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("session", false, nil, nil)
    end,
    -- The core with a renewal period of 20 s and of 30 s, the longest the option accepts: the
    -- lease and renewal scenarios measure the range of `renewSeconds` (docs/bench.md).
    -- The core with its switches and audit on every server: the scenarios of the switches
    -- (`setSwitch`, X1) and of the audit (I2, I3) run on it.
    ["playerdata-modules"] = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("session", nil, nil, true)
    end,
    ["playerdata-renew20"] = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("session", nil, 20, nil)
    end,
    ["playerdata-renew30"] = function(): AdapterTypes.Adapter
        return createPlayerDataAdapter("session", nil, 30, nil)
    end,
    -- ProfileStore 1.0.3 as patched by Scribe, with the library's own settings.
    profilestore = function(): AdapterTypes.Adapter
        return createProfileStoreAdapter()
    end,
    -- The same with an auto-save every 60 seconds, a common setting in games.
    ["profilestore-60"] = function(): AdapterTypes.Adapter
        return createProfileStoreAdapter({ autoSavePeriod = 60 })
    end,
    -- The deliberately broken module that proves the invariants bite.
    naive = function(): AdapterTypes.Adapter
        return createNaiveAdapter("plain")
    end,
    -- The same, with its two-write "transaction" offered as a transaction across keys.
    ["naive-transact"] = function(): AdapterTypes.Adapter
        return createNaiveAdapter("transact")
    end,
    -- The same again, with naive transfers, audit and tools, for the scenarios of the modules.
    ["naive-modules"] = function(): AdapterTypes.Adapter
        return createNaiveAdapter("modules")
    end,
}

return adapterFactories
