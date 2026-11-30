-- The digests below were taken from the bench as it stood before any change made only to speed it
-- up (the commit that added `fingerprint`). Every such change must leave them as they are: the
-- same seed must record the same history, values included, and be judged the same. A change that
-- means to alter what the bench simulates or checks updates them, and says so in its commit.
--
-- `lune run bench -- fingerprint --seeds 40 --adapter <name>` gives the same digests for every
-- seed, to compare a whole sweep before and after.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local fingerprintRun = require("./fingerprintRun")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

-- One case a line: adapter, scenario, seed, whether the read cache is on, then the two digests.
-- Chosen to cover every adapter, the read cache off, large values (unboundedList), refused values
-- (refusedString), transfers, transactions and the tools, at a few seconds for the whole list.
local CASES: { string } = {
    "profilestore soup 1 cache 9d5b7cfd5589305a d0761d010d4f9726",
    "profilestore frozenServer 2 cache fc7488f9d5d86438 bf2e98e2741ac284",
    "profilestore massDepartures 1 cache 5a5ae7136ce3f4ff 4ff2269c2266e31e",
    "profilestore receiptReplay 3 cache 70f18e3658985853 a694996a9d30490c",
    "profilestore dataStoreOutage5Min 2 cache 57ef755c0977ebf3 c06e378d1cfb75b6",
    "profilestore unboundedList 1 cache 7f7189990f73d090 23ec72b6f68425d5",
    "profilestore refusedString 2 cache 1e95914691f8a7a1 7a730c7a45dc109c",
    "profilestore changeOfServer 1 nocache 4c0e267d18a1c610 6374b513002b4921",
    "naive-modules transactionInterleaved 1 cache 7139002202a78d1a 885a7a632994df17",
    "naive-modules floodedInbox 2 cache 50c4adec027f4a44 eab780b030af1420",
    "naive-modules refusedString 1 cache 79345dc2f1eed070 5365f062d46b8825",
    "naive-modules conservationAudit 1 cache b61a4ecde74c3eab d33a86643911b066",
    "naive-modules erasureWhileConnected 2 cache 78877af4581738ac 7fb0470895be08d5",
    "naive frozenServer 4 cache a1325a04f3c92369 1336ac4fd9ffd80c",
    "naive giftThenCrash 1 cache d5ab23e4dcce1844 f27cb38dc796e908",
    "naive-transact sameItemTwoTrades 5 cache d0dff4edab91c7e5 d1258db68dfb6e1f",
}

return function(spec: SpecTypes.Spec)
    spec.test("a fixed seed records the same history and gets the same verdicts as before", function(expect)
        for _, case in CASES do
            local adapter, name, seed, cache, history, verdicts = table.unpack(string.split(case, " "))
            local found = false
            for _, scenario in scenarios do
                if scenario.name == name then
                    found = true
                    local cacheOff = cache == "nocache"
                    local result =
                        runScenario(scenario, adapterFactories[adapter](), tonumber(seed) or 0, { cacheOff = cacheOff })
                    expect.truthy(result.applicable, `{case}: runs`)
                    expect.equal(fingerprintRun(result, checkHistory(result)), `{history} {verdicts}`, case)
                end
            end
            expect.truthy(found, `a scenario named {name}`)
        end
    end)
end
