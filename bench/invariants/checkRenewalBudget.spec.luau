local InvariantFormat = require("./InvariantFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("./checkHistory")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

return function(spec: SpecTypes.Spec)
    local adapter = adapterFactories.naive()

    -- A server that writes the record of one player `writes` times in a bracketed span.
    local function held(writes: number, holdSeconds: number, heldAtEnd: number)
        return checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            world.history.record({ kind = "budgetStart", server = "A", amount = 1 })
            for count = 1, writes do
                store:SetAsync(adapter.keyOf(1001), { rev = count })
            end
            world.sleep(holdSeconds)
            world.history.record({ kind = "budgetEnd", server = "A", amount = heldAtEnd })
        end)
    end

    spec.test("a few writes in a long span are measured and breach nothing", function(expect)
        local report = held(12, 120, 1)
        expect.equal(countViolations(report, "E10"), 0)
        expect.equal(countViolations(report, "E3"), 0)
        -- Twelve writes in a little over two minutes, against 320 a minute for one player.
        expect.truthy(report.metrics.writeShare > 0.015 and report.metrics.writeShare < 0.02, "the share")
        expect.truthy(report.metrics.serverWriteShare > report.metrics.writeShare, "the server has the smaller budget")
    end)

    spec.test("writes over the stated share of the budget breach E10", function(expect)
        local report = held(40, 0, 1)
        expect.truthy(report.metrics.writeShare > InvariantFormat.RENEW_BUDGET_SHARE, "over the share")
        expect.equal(countViolations(report, "E10", "more than their share"), 1)
    end)

    spec.test("a throttle code in the span breaches E10, and outside it is not this check's", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            local throttled: SimTypes.EventFields =
                { kind = "throttled", server = "A", key = adapter.keyOf(1001), id = "UpdateAsync" }
            world.history.record(table.clone(throttled))
            world.history.record({ kind = "budgetStart", server = "A", amount = 1 })
            throttled.detail = "experience"
            world.history.record(table.clone(throttled))
            world.sleep(60)
            world.history.record({ kind = "budgetEnd", server = "A", amount = 1 })
            world.history.record(table.clone(throttled))
        end)
        expect.equal(countViolations(report, "E10", "throttle code"), 1)
        expect.equal(report.metrics.throttled, 1)
    end)

    spec.test("a span that holds several records per player is measured, and counts every store", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            local server = world.addServer("A")
            local profiles, slots = server.getDataStore(adapter.store), server.getDataStore("bench.own.test.v1.u1001")
            world.history.record({ kind = "budgetStart", server = "A", amount = 1, detail = "measure" })
            for count = 1, 20 do
                profiles:SetAsync(adapter.keyOf(1001), { rev = count })
                slots:SetAsync("s1", { rev = count })
            end
            world.history.record({ kind = "budgetEnd", server = "A", amount = 1 })
        end)
        expect.truthy(report.metrics.writeShare > InvariantFormat.RENEW_BUDGET_SHARE, "over the share of one record")
        expect.equal(countViolations(report, "E10"), 0, "measured, not judged")
    end)

    spec.test("a record that is no longer held at the end breaches E3", function(expect)
        expect.equal(countViolations(held(1, 60, 0), "E3", "not held to the end"), 1)
    end)

    spec.test("the fake records the throttle code of an emptied experience budget", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            local server = world.addServer("A")
            local store = server.getDataStore(adapter.store)
            world.history.record({ kind = "budgetStart", server = "A", amount = 0 })
            -- With no player the experience may write 300 times a minute: these go over it.
            local failed = 0
            for count = 1, 340 do
                server.spawn(function()
                    local ok = pcall(function()
                        store:SetAsync(`k{count}`, count)
                    end)
                    if not ok then
                        failed += 1
                    end
                end)
            end
            world.sleep(30)
            world.history.record({ kind = "budgetEnd", server = "A", amount = 0, detail = tostring(failed) })
        end)
        expect.truthy(report.metrics.throttled > 0, "throttled requests are counted")
        expect.truthy(countViolations(report, "E10", "throttle code") > 0)
    end)

    spec.test("fullServerRenewals on the baseline measures a share and breaches nothing", function(expect)
        for _, scenario in scenarios do
            if scenario.name == "fullServerRenewals" then
                local report = checkHistory(runScenario(scenario, adapterFactories.profilestore(), 1))
                expect.equal(report.violations, {})
                expect.truthy(report.metrics.writeShare > 0, "its auto-saves are counted")
                expect.truthy(report.metrics.writeShare < InvariantFormat.RENEW_BUDGET_SHARE)
            end
        end
    end)
end
