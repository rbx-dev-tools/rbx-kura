local AuditFormat = require("./AuditFormat")
local AuditTypes = require("./AuditTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createAnalyticsSink = require("./createAnalyticsSink")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")

local function eventOf(userId: number, delta: number, balance: number?): AuditTypes.OperationEvent
    return {
        operation = "Coins.earn",
        id = userId,
        record = `mygame.player.test.v1/u{userId}`,
        deltas = { coins = delta },
        balances = if balance ~= nil then { coins = balance } else nil,
        uniquesIn = {},
        uniquesOut = {},
        build = "318",
        server = "job",
        at = 1796054400,
    }
end

local function batchOf(events: { AuditTypes.OperationEvent }): AuditTypes.Batch
    return { server = "job", build = "318", sequence = 1, dropped = 0, events = events }
end

type Bench = {
    sink: AuditTypes.Sink,
    logged: { string },
    counts: { [string]: number },
    warnings: { string },
}

local function createBench(broken: number?): Bench
    local logged: { string } = {}
    local counts: { [string]: number } = {}
    local warnings: { string } = {}
    local services = createMemoryWorld().server("job")
    local report = table.clone(services.report)
    report.warn = function(message: string)
        table.insert(warnings, message)
    end
    report.count = function(name: string, amount: number)
        counts[name] = (counts[name] or 0) + amount
    end
    services.report = report
    local playerData = createPlayerData({ services = services, game = "mygame", dataVersion = 1 })
    local analytics: AuditTypes.Analytics = {
        logEconomyEvent = function(
            userId: number,
            flow: "Source" | "Sink",
            currency: string,
            amount: number,
            endingBalance: number,
            transactionType: string,
            _itemSku: string?
        )
            if userId == broken then
                error("the player left")
            end
            table.insert(logged, `{userId} {flow} {amount} {currency} -> {endingBalance} {transactionType}`)
        end,
    }
    local sink = createAnalyticsSink(playerData, { analytics = analytics })
    return { sink = sink, logged = logged, counts = counts, warnings = warnings }
end

return function(spec: SpecTypes.Spec)
    spec.test("every event of a batch is logged as an economy event", function(expect)
        local bench = createBench()
        bench.sink.send(batchOf({ eventOf(1234567890, 25, 125), eventOf(2345678901, -10, 0) }))
        expect.equal(bench.logged, {
            "1234567890 Source 25 coins -> 125 Gameplay",
            "2345678901 Sink 10 coins -> 0 Gameplay",
        })
        expect.equal(bench.counts, {})
    end)

    spec.test("a call that raises is counted and the batch goes on", function(expect)
        local bench = createBench(1234567890)
        bench.sink.send(batchOf({ eventOf(1234567890, 25, 125), eventOf(2345678901, 5, 5) }))
        expect.equal(bench.logged, { "2345678901 Source 5 coins -> 5 Gameplay" })
        expect.equal(bench.counts[AuditFormat.COUNT_ANALYTICS_FAILED], 1)
    end)

    spec.test("events with no balance are counted, and the game is told once", function(expect)
        local bench = createBench()
        bench.sink.send(batchOf({ eventOf(1234567890, 25), eventOf(1234567890, 5), eventOf(1234567890, 1, 31) }))
        expect.equal(bench.logged, { "1234567890 Source 1 coins -> 31 Gameplay" })
        expect.equal(bench.counts[AuditFormat.COUNT_ANALYTICS_SKIPPED], 2)
        expect.equal(#bench.warnings, 1)
    end)

    spec.test("with no AnalyticsService in the services and none given, it raises", function(expect)
        local playerData =
            createPlayerData({ services = createMemoryWorld().server("job"), game = "mygame", dataVersion = 1 })
        local message = expect.fails(function()
            createAnalyticsSink(playerData, nil)
        end)
        expect.equal(message, AuditFormat.NO_ANALYTICS)
    end)
end
