-- The bite of the purge scenario (design 11.3, "Bounded memory"): a purge broken on purpose must
-- be caught by the checker of the transfers, or the scenario that judges the real one proves
-- nothing. Each bite is caught on every seed tried here.
local SpecTypes = require("../spec/SpecTypes")
local TransferTypes = require("./TransferTypes")
local checkTransfers = require("./checkTransfers")
local createPurgeStory = require("./createPurgeStory")
local runTransferScenario = require("./runTransferScenario")

local function rules(bite: TransferTypes.PurgeBite, seed: number): { [string]: boolean }
    local found: { [string]: boolean } = {}
    for _, violation in checkTransfers(runTransferScenario(createPurgeStory(bite), seed)).violations do
        found[`{violation.id}: {violation.rule}`] = true
    end
    return found
end

return function(spec: SpecTypes.Spec)
    spec.test("a source forgotten as soon as the key holds it loses transfers still on their way", function(expect)
        for seed = 1, 2 do
            local found = rules("early", seed)
            expect.truthy(
                found["T3: a gift was lost: its debit is durable, nothing is credited or on its way"],
                `seed {seed}: the loss is caught`
            )
        end
    end)

    spec.test("a source forgotten without its floor credits a deposit tried again twice", function(expect)
        for seed = 1, 2 do
            local found = rules("noFloor", seed)
            expect.truthy(found["T3: a gift was credited more than once"], `seed {seed}: the double credit is caught`)
        end
    end)
end
