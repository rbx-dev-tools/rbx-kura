-- The digests below were taken from the bench as it stood before any change made only to speed it
-- up (the commit that added `fingerprint`). Every such change must leave them as they are: the
-- same seed must record the same history, values included, and be judged the same. A change that
-- means to alter what the bench simulates or checks updates them, and says so in its commit.
-- The report digests were taken again when the measures of the write budget (`writeShare`,
-- `serverWriteShare`, `throttled`, E10) joined `InvariantFormat.METRICS`: every history digest
-- stayed, and every report without those three lines still had the digest held before.
-- They were taken again when the rest pass (`restPass`) and the measure `preparedAtRest` came in:
-- every history digest stayed but those of `naive-modules`, the one adapter here with a sweep,
-- whose runs now go on past `rest`; its verdicts changed only by what the pass and the T1 of a
-- vanished item add (a debit its reload drops from the outbox, T3; items, T1).
-- The history digests of `naive-modules` were taken again when the audit left the bench: its
-- events are no longer recorded; every verdict digest stayed.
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
    "profilestore soup 1 cache 9d5b7cfd5589305a d227852ba1e8091e",
    "profilestore frozenServer 2 cache fc7488f9d5d86438 5fd60f3ebbf2a465",
    "profilestore massDepartures 1 cache 5a5ae7136ce3f4ff 3f0cf755a8486038",
    "profilestore receiptReplay 3 cache 70f18e3658985853 6a32cb8560ce8ec1",
    "profilestore dataStoreOutage5Min 2 cache 57ef755c0977ebf3 4195fb39ba06b8ed",
    "profilestore unboundedList 1 cache 7f7189990f73d090 2b4e8c28516163ab",
    "profilestore refusedString 2 cache 1e95914691f8a7a1 bc98cc1bd64a345c",
    "profilestore changeOfServer 1 nocache 4c0e267d18a1c610 ef0a5fce2d4c9e0f",
    "naive-modules transactionInterleaved 1 cache ae02706a6895a10b 720d234984eb4b85",
    "naive-modules floodedInbox 2 cache 8ca972beb0a6fa29 14e1094073526ac8",
    "naive-modules refusedString 1 cache b31400b6e7875437 2f1380dcdda65ad3",
    "naive-modules erasureWhileConnected 2 cache bdbea328fcc92f80 e4a53c4dd9f90205",
    "naive frozenServer 4 cache a1325a04f3c92369 2386e99fd92d2da2",
    "naive giftThenCrash 1 cache d5ab23e4dcce1844 99cabe65913d417c",
    "naive-transact sameItemTwoTrades 5 cache d0dff4edab91c7e5 8778691186d3dead",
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
