-- The adapters the bench can run, by the name given on the command line. Each entry builds a fresh
-- adapter; building one reads the library's source, so do it outside any simulated thread.
local AdapterTypes = require("./AdapterTypes")
local createKuraAdapter = require("./createKuraAdapter")
local createNaiveAdapter = require("./createNaiveAdapter")
local createProfileStoreAdapter = require("./createProfileStoreAdapter")

local adapterFactories: { [string]: () -> AdapterTypes.Adapter } = {
    -- The core of this repository.
    kura = function(): AdapterTypes.Adapter
        return createKuraAdapter(nil, nil)
    end,
    -- The same with values left unfrozen, the default before docs/values.md measured the freeze.
    ["kura-unfrozen"] = function(): AdapterTypes.Adapter
        return createKuraAdapter(false, nil)
    end,
    -- The core with a renewal period of 20 s, 30 s and 60 s, the longest the option accepts: the
    -- lease and renewal scenarios measure the range of `renewSeconds` (docs/bench.md).
    ["kura-renew20"] = function(): AdapterTypes.Adapter
        return createKuraAdapter(nil, 20)
    end,
    ["kura-renew30"] = function(): AdapterTypes.Adapter
        return createKuraAdapter(nil, 30)
    end,
    ["kura-renew60"] = function(): AdapterTypes.Adapter
        return createKuraAdapter(nil, 60)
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
    -- The same again, with naive transfers and tools, for the scenarios of the modules.
    ["naive-modules"] = function(): AdapterTypes.Adapter
        return createNaiveAdapter("modules")
    end,
}

return adapterFactories
