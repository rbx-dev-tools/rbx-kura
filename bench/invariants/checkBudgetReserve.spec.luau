local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("./checkHistory")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

return function(spec: SpecTypes.Spec)
    local adapter = adapterFactories.naive()

    -- A server of one player that writes the record `writes` times within a minute of a span
    -- bracketed with a reserve.
    local function held(writes: number, reserve: number, heldAtEnd: number)
        return checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            world.history.record({ kind = "reserveStart", server = "A", amount = 1, detail = tostring(reserve) })
            for count = 1, writes do
                store:SetAsync(adapter.keyOf(1001), { rev = count })
            end
            world.sleep(120)
            world.history.record({ kind = "reserveEnd", server = "A", amount = heldAtEnd })
        end)
    end

    spec.test("writes within what the reserve leaves breach nothing", function(expect)
        -- One player brings 20 writes a minute: a reserve of 0.5 leaves 10.
        expect.equal(countViolations(held(10, 0.5, 1), "E3"), 0)
    end)

    spec.test("one write more in a minute takes from the reserve", function(expect)
        local report = held(11, 0.5, 1)
        expect.equal(countViolations(report, "E3", "took from the share"), 1)
        expect.equal(countViolations(held(11, 0.25, 1), "E3"), 0, "a smaller reserve leaves it room")
    end)

    spec.test("a record lost in the span is reported", function(expect)
        expect.equal(countViolations(held(1, 0.5, 0), "E3", "not held to the end"), 1)
    end)

    spec.test("the core keeps the reserve on a full server whose game makes its own requests", function(expect)
        local ran = 0
        for _, scenario in scenarios do
            if scenario.name == "reserveKept50" or scenario.name == "reserveKept100" then
                ran += 1
                local report = checkHistory(runScenario(scenario, adapterFactories.playerdata(), 1))
                expect.equal(report.violations, {}, scenario.name)
                expect.equal(report.metrics.throttled, 0, scenario.name)
            end
        end
        expect.equal(ran, 2)
    end)
end
