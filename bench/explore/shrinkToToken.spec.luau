-- Exploration and shrinking on a real story with a deliberately broken library: the naive
-- transaction (`naive-transact`) breaches `transactionInterleaved`, which draws its injection, its
-- write and its target from the scenario stream.
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local benchRunWith = require("./benchRunWith")
local createReplayPrng = require("../sim/createReplayPrng")
local decodeTape = require("./decodeTape")
local exploreScenario = require("./exploreScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")
local shrinkToToken = require("./shrinkToToken")

return function(spec: SpecTypes.Spec)
    spec.test("a breach the exploration finds shrinks to a token that replays it", function(expect)
        local scenario = scenarioNamed("transactionInterleaved")
        assert(scenario ~= nil, "the scenario")
        local runWith = benchRunWith(scenario, adapterFactories["naive-transact"](), 1)
        local report = exploreScenario(runWith)
        expect.truthy(report.complete, "every combination")
        local first = nil
        for _, run in report.runs do
            first = first or if #run.breaches > 0 then run else nil
        end
        assert(first ~= nil, "the naive transaction breaches some case")
        expect.equal(runWith(createReplayPrng(first.tape)).breaches, first.breaches, "its tape replays it")

        local id = first.breaches[1]
        local text = shrinkToToken(first.tape, 1, id, runWith, "replay")
        local token = decodeTape(string.match(text, "%-%-tape (%S+)") or "")
        assert(token ~= nil, `a token in: {text}`)
        expect.equal(token.seed, 1, "the seed")
        expect.truthy(#token.tape <= #first.tape, "no longer than the tape it came from")
        local replayed = runWith(createReplayPrng(token.tape)).breaches
        expect.truthy(table.find(replayed, id) ~= nil, `the shrunk tape still breaches {id}`)
    end)
end
