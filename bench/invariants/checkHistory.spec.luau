-- The invariants must bite. The naive adapter (GetAsync, SetAsync, no lock, template on a failed
-- read) is run through the scenarios and has to be caught on each guarantee it breaks; ProfileStore
-- has to pass where it is known to be sound, and be caught on the one window it is known to leave.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("./checkHistory")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

-- Violations by requirement id over the seeds `first` to `last` of one scenario.
local function breaches(name: string, adapter: string, first: number, last: number): { [string]: number }
    local counts: { [string]: number } = {}
    for _, scenario in scenarios do
        if scenario.name == name then
            for seed = first, last do
                for _, violation in checkHistory(runScenario(scenario, adapterFactories[adapter](), seed)).violations do
                    counts[violation.id] = (counts[violation.id] or 0) + 1
                end
            end
        end
    end
    return counts
end

return function(spec: SpecTypes.Spec)
    spec.test("naive: two servers write the same record (P1) and value leaves a stale one (P2)", function(expect)
        local counts = breaches("lostReleaseMessage", "naive", 1, 3)
        expect.truthy((counts.P1 or 0) > 0, "P1")
        expect.truthy((counts.P2 or 0) > 0, "P2")
    end)

    spec.test("naive: a gift is duplicated or a unique item ends in two places (T1, I1)", function(expect)
        local counts = breaches("lostReleaseMessage", "naive", 1, 3)
        expect.truthy((counts.T1 or 0) > 0, "T1")
        expect.truthy((counts.I1 or 0) > 0, "I1")
    end)

    spec.test("naive: the template is saved over existing data after a failed read (E5)", function(expect)
        expect.truthy((breaches("dataStoreOutage5Min", "naive", 1, 3).E5 or 0) > 0, "E5")
    end)

    spec.test("naive: a purchase is answered granted and then lost (T5)", function(expect)
        expect.truthy((breaches("dataStoreOutage5Min", "naive", 1, 5).T5 or 0) > 0, "T5")
    end)

    spec.test("naive: shutdown returns while releases are in flight (E4)", function(expect)
        expect.truthy((breaches("shutdownFiftyPlayers", "naive", 1, 2).E4 or 0) > 0, "E4")
    end)

    spec.test("naive with transactions: a two-write transaction is caught half done (T2)", function(expect)
        expect.truthy((breaches("transactionInterleaved", "naive-transact", 1, 20).T2 or 0) > 0, "T2")
    end)

    spec.test("ProfileStore: clean hand-offs breach nothing", function(expect)
        for _, name in { "changeOfServer", "rapidRejoinSameServer", "rejoinOldPlayerReferenced", "unnoticedDeparture" } do
            expect.equal(breaches(name, "profilestore", 1, 3), {}, name)
        end
    end)

    spec.test(
        "ProfileStore: an absent lock is not taken for its own, and writes stay the owner's (P1)",
        function(expect)
            local counts = breaches("stolenReleasedThenOldWrites", "profilestore", 1, 5)
            expect.equal(counts.P1, nil, "P1")
            expect.equal(counts.E1, nil, "E1")
        end
    )

    spec.test("ProfileStore: a holder that missed the release message goes on serving (P2)", function(expect)
        expect.truthy((breaches("lostReleaseMessage", "profilestore", 1, 3).P2 or 0) > 0, "P2")
    end)

    spec.test("ProfileStore: a purchase whose save cannot land is never answered granted (T5)", function(expect)
        expect.equal(breaches("receiptGrantImpossible", "profilestore", 1, 5).T5, nil)
    end)
end
