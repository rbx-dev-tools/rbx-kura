-- The digests below were taken from the bench as it stood before any change made only to speed it
-- up (the commit that added `fingerprint`). Every such change must leave them as they are: the
-- same seed must record the same history, values included, and be judged the same. A change that
-- means to alter what the bench simulates or checks updates them, and says so in its commit.
-- The report digests were taken again when the measures of the write budget (`writeShare`,
-- `serverWriteShare`, `throttled`, E10) joined `InvariantFormat.METRICS`: every history digest
-- stayed, and every report without those three lines still had the digest held before.
--
-- `lune run bench -- fingerprint --seeds 40 --adapter <name>` gives the same digests for every
-- seed, to compare a whole sweep before and after.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("../invariants/checkHistory")
local fingerprintRun = require("./fingerprintRun")
local runScenario = require("../scenarios/runScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")

-- One case a line: adapter, scenario, seed, whether the read cache is on, then the two digests.
-- Chosen to cover every adapter, the read cache off, large values (unboundedList), refused values
-- (refusedString), transfers, transactions and the tools, at a few seconds for the whole list.
local CASES: { string } = {
    "profilestore soup 1 cache 9d5b7cfd5589305a fb887b83e4c03888",
    "profilestore frozenServer 2 cache fc7488f9d5d86438 8fe58274f6ec7726",
    "profilestore massDepartures 1 cache 5a5ae7136ce3f4ff 5304cdc61c689c61",
    "profilestore receiptReplay 3 cache 70f18e3658985853 6b8b71040b7ab82b",
    "profilestore dataStoreOutage5Min 2 cache 57ef755c0977ebf3 c0c5fc15cd2d49d9",
    "profilestore unboundedList 1 cache 7f7189990f73d090 c9e567970ac202f7",
    "profilestore refusedString 2 cache 1e95914691f8a7a1 96b6976630a50346",
    "profilestore changeOfServer 1 nocache 4c0e267d18a1c610 cab3febfa1512543",
    "naive-modules transactionInterleaved 1 cache 7139002202a78d1a fa1825a8c84baf22",
    "naive-modules floodedInbox 2 cache 50c4adec027f4a44 bd6f6a29b4f9752b",
    "naive-modules refusedString 1 cache 79345dc2f1eed070 26bdd2a25003360c",
    "naive-modules conservationAudit 1 cache b61a4ecde74c3eab 718eb6c074a6d171",
    "naive-modules erasureWhileConnected 2 cache 78877af4581738ac 332235f74d4cd39f",
    "naive frozenServer 4 cache a1325a04f3c92369 40bf9176dcc2f671",
    "naive giftThenCrash 1 cache d5ab23e4dcce1844 3ea56bcc12cf2f6d",
    "naive-transact sameItemTwoTrades 5 cache d0dff4edab91c7e5 30fa971817489669",
}

return function(spec: SpecTypes.Spec)
    spec.test("a fixed seed records the same history and gets the same verdicts as before", function(expect)
        for _, case in CASES do
            local adapter, name, seed, cache, history, verdicts = table.unpack(string.split(case, " "))
            local scenario = scenarioNamed(name)
            expect.truthy(scenario ~= nil, `a scenario named {name}`)
            if scenario ~= nil then
                local cacheOff = cache == "nocache"
                local result =
                    runScenario(scenario, adapterFactories[adapter](), tonumber(seed) or 0, { cacheOff = cacheOff })
                expect.truthy(result.applicable, `{case}: runs`)
                expect.equal(fingerprintRun(result, checkHistory(result)), `{history} {verdicts}`, case)
            end
        end
    end)
end
