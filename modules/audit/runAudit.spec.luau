local AuditFormat = require("./AuditFormat")
local AuditTypes = require("./AuditTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createAuditBench = require("../../bench/modules/createAuditBench")

local PERIOD = AuditFormat.AUDIT_FLUSH_SECONDS
local TIMEOUT = AuditFormat.AUDIT_SEND_TIMEOUT_SECONDS

-- The sum of every coin difference in the batches.
local function total(batches: { AuditTypes.Batch }): number
    local sum = 0
    for _, batch in batches do
        for _, event in batch.events do
            sum += event.deltas.coins or 0
        end
    end
    return sum
end

return function(spec: SpecTypes.Spec)
    spec.test("an applied operation becomes one event, with no request", function(expect)
        local bench = createAuditBench({
            category = { ["Coins.earn"] = "Gameplay" },
            once = {
                ["Coins.earn"] = function(amount: number): string
                    return `earn-{amount}`
                end,
            },
        })
        bench.apply(1234567890, 25)
        expect.equal(#bench.received, 0, "nothing is sent by the operation itself")
        expect.equal(bench.audit.stats().waiting, 1)
        bench.ports.advance(PERIOD)
        expect.equal(#bench.landed, 1)
        expect.equal(bench.landed[1], {
            server = "job",
            build = "318",
            sequence = 1,
            dropped = 0,
            events = {
                {
                    operation = "Coins.earn",
                    category = "Gameplay",
                    id = 1234567890,
                    record = "player/u1234567890",
                    deltas = { coins = 25 },
                    balances = { coins = 25 },
                    uniquesIn = {},
                    uniquesOut = {},
                    once = "earn-25",
                    session = "job#1",
                    build = "318",
                    server = "job",
                    at = bench.ports.clocks.time() - PERIOD,
                },
            },
        })
        expect.equal(bench.audit.stats().sent, 1)
    end)

    spec.test("an operation the settings do not name has no category and no once", function(expect)
        local bench = createAuditBench({
            once = {
                ["Coins.spend"] = function(): string
                    error("broken")
                end,
            },
        })
        bench.apply(1234567890, 25)
        bench.apply(1234567890, -5)
        bench.ports.advance(PERIOD)
        local events = bench.landed[1].events
        expect.equal(events[1].category, nil)
        expect.equal(events[1].once, nil)
        expect.equal(events[2].once, nil, "a once that raises gives none")
        expect.equal(bench.ports.counts["audit.once.failed"], 1)
    end)

    spec.test("nothing is sent when nothing happened", function(expect)
        local bench = createAuditBench()
        bench.ports.advance(PERIOD * 3)
        expect.equal(#bench.received, 0)
    end)

    spec.test("a full batch leaves without waiting for the period, from another thread", function(expect)
        local bench = createAuditBench({ batchEvents = 3 })
        for _ = 1, 7 do
            bench.apply(1234567890, 1)
        end
        expect.equal(#bench.received, 0, "never inside the operation")
        bench.ports.advance(0)
        expect.equal(#bench.landed, 2)
        expect.equal(#bench.landed[1].events, 3)
        expect.equal(bench.audit.stats().waiting, 1)
        bench.ports.advance(PERIOD)
        expect.equal(#bench.landed, 3)
        expect.equal({ bench.landed[1].sequence, bench.landed[2].sequence, bench.landed[3].sequence }, { 1, 2, 3 })
        expect.equal(bench.audit.stats().sent, 7)
    end)

    spec.test("a batch given up on and answered late is counted once, as lost", function(expect)
        local bench = createAuditBench()
        bench.sink("slow", TIMEOUT + 10)
        bench.apply(1234567890, 1)
        bench.apply(1234567890, 1)
        bench.ports.advance(PERIOD + TIMEOUT)
        expect.equal(bench.audit.stats().lostBatches, 1)
        bench.ports.advance(10)
        expect.equal(#bench.landed, 1, "the collector did receive it")
        local stats = bench.audit.stats()
        expect.equal({ stats.sent, stats.lostBatches, stats.lostEvents }, { 0, 1, 2 })
        -- The slot it held was freed once: two batches at a time still, not three.
        bench.sink("hang")
        for _ = 1, 3 do
            bench.apply(1234567890, 1)
            bench.audit.flush()
        end
        expect.equal(#bench.received, 1 + AuditFormat.AUDIT_SENDS_IN_FLIGHT)
    end)

    spec.test("a batch the sink raises on is lost, counted and never sent again", function(expect)
        local bench = createAuditBench()
        bench.sink("raise")
        bench.apply(1234567890, 5)
        bench.ports.advance(PERIOD)
        bench.sink("ok")
        bench.apply(1234567890, 7)
        bench.ports.advance(PERIOD)
        expect.equal(#bench.received, 2)
        expect.equal(#bench.landed, 1)
        expect.equal(bench.landed[1].sequence, 2, "the collector sees that batch 1 is missing")
        local stats = bench.audit.stats()
        expect.equal({ stats.sent, stats.lostBatches, stats.lostEvents }, { 1, 1, 1 })
        expect.equal(bench.ports.counts[AuditFormat.COUNT_LOST_BATCHES], 1)
    end)

    spec.test("a sink that never answers blocks nothing and is given up on", function(expect)
        local bench = createAuditBench({ batchEvents = 2 })
        bench.sink("hang")
        for _ = 1, 10 do
            bench.apply(1234567890, 1)
        end
        bench.ports.advance(0)
        expect.equal(#bench.received, AuditFormat.AUDIT_SENDS_IN_FLIGHT, "a few batches at a time")
        expect.equal(bench.audit.stats().waiting, 6)
        bench.ports.advance(TIMEOUT)
        expect.equal(bench.audit.stats().lostBatches, 2)
        bench.sink("ok")
        bench.ports.advance(PERIOD)
        expect.equal(bench.audit.stats().waiting, 0)
        expect.equal(#bench.landed, 3)
        expect.equal(bench.ports.errors, {})
    end)

    spec.test("the buffer is bounded: what does not fit is dropped and the next batch says so", function(expect)
        local bench = createAuditBench({ batchEvents = 2, bufferEvents = 4 })
        bench.sink("hang")
        for _ = 1, 4 do
            bench.apply(1234567890, 1)
        end
        bench.ports.advance(0)
        for _ = 1, 9 do
            bench.apply(1234567890, 1)
        end
        local stats = bench.audit.stats()
        expect.equal({ stats.emitted, stats.waiting, stats.dropped }, { 13, 4, 5 })
        bench.sink("ok")
        bench.ports.advance(TIMEOUT + PERIOD)
        expect.equal(bench.landed[1].dropped, 5)
        expect.equal(bench.landed[1].sequence, 3)
        expect.equal(bench.landed[2].dropped, 0)
        expect.equal(bench.ports.counts[AuditFormat.COUNT_DROPPED], 5)
    end)

    spec.test("drops are reported even when no event is left to send", function(expect)
        local bench = createAuditBench({ bufferEvents = 0 })
        bench.apply(1234567890, 1)
        bench.ports.advance(PERIOD)
        expect.equal(#bench.landed, 1)
        expect.equal(bench.landed[1].events, {})
        expect.equal(bench.landed[1].dropped, 1)
    end)

    spec.test("a module adds its own events, with the other record", function(expect)
        local bench = createAuditBench()
        bench.audit.emit({
            operation = "Coins.gift",
            id = 1234567890,
            record = "player/u1234567890",
            deltas = { coins = -50 },
            uniquesIn = {},
            uniquesOut = {},
            counterpart = "player/u2345678901",
            build = "318",
            server = "job",
            at = 1796054400,
        })
        bench.ports.advance(PERIOD)
        expect.equal(bench.landed[1].events[1].counterpart, "player/u2345678901")
    end)

    spec.test("a shutdown sends everything that waits and lets it land", function(expect)
        local bench = createAuditBench({ batchEvents = 2 })
        bench.sink("hang")
        for _ = 1, 4 do
            bench.apply(1234567890, 1)
        end
        bench.ports.advance(0)
        bench.sink("slow", 1)
        for _ = 1, 6 do
            bench.apply(1234567890, 1)
        end
        local closed = false
        bench.ports.tasks.spawn(function()
            local beforeClose = bench.plugin.beforeClose
            if beforeClose ~= nil then
                beforeClose()
            end
            closed = true
        end)
        expect.equal(#bench.received, 5, "every batch left, whatever was in flight")
        expect.equal(closed, false)
        bench.ports.advance(AuditFormat.AUDIT_CLOSE_WAIT_SECONDS + 0.5)
        expect.equal(closed, true, "the wait is bounded: two batches never answered")
        expect.equal(#bench.landed, 3)
    end)

    spec.test("an operation applied while the shutdown releases is sent when its session ends", function(expect)
        -- A trade decided while its participants release: its steps are applied after the
        -- plug-ins were told of the close, and before the release writes them (design 11.4).
        local bench = createAuditBench()
        bench.apply(1234567890, 5)
        local plugin = bench.plugin
        bench.ports.tasks.spawn(function()
            local beforeClose = plugin.beforeClose
            if beforeClose ~= nil then
                beforeClose()
            end
        end)
        expect.equal(#bench.received, 1, "what waited left at the close")
        bench.apply(1234567890, -16)
        expect.equal(bench.audit.stats().waiting, 1, "the event is kept, not dropped")
        expect.equal(bench.audit.stats().dropped, 0)
        bench.endSession()
        expect.equal(#bench.received, 2, "and leaves when the session ends, before the server closes")
        expect.equal(total(bench.received), -11, "the collector's sum is the store's")
        bench.endSession()
        expect.equal(#bench.received, 2, "a session that ends with nothing waiting sends nothing")
    end)

    spec.test("before the shutdown, the end of a session sends nothing by itself", function(expect)
        local bench = createAuditBench()
        bench.apply(1234567890, 5)
        bench.endSession()
        expect.equal(#bench.received, 0, "the batch waits for its period")
        bench.ports.advance(PERIOD)
        expect.equal(#bench.received, 1)
    end)

    spec.test("stop ends the listening and the flushing", function(expect)
        local bench = createAuditBench()
        bench.apply(1234567890, 1)
        bench.audit.stop()
        expect.equal(bench.listening(), false)
        bench.ports.advance(PERIOD * 2)
        expect.equal(#bench.received, 0)
    end)

    spec.test("the plug-in owns no zone, so every zone is carried through by the core", function(expect)
        local bench = createAuditBench()
        expect.equal(bench.plugin.zones, {})
        expect.equal(bench.plugin.merge, nil)
    end)

    spec.test("conservation: with no hole, the collector's sum is the ledger's", function(expect)
        local bench = createAuditBench({ batchEvents = 50 })
        local ledger = 0
        local state = 20261130
        for index = 1, 2000 do
            state = (state * 48271) % 2147483647
            local coins = state % 201 - 100
            ledger += coins
            bench.apply(1234567890 + index % 7, coins)
            if index % 97 == 0 then
                bench.ports.advance(PERIOD / 4)
            end
        end
        bench.ports.advance(PERIOD)
        local stats = bench.audit.stats()
        expect.equal({ stats.dropped, stats.lostBatches, stats.waiting }, { 0, 0, 0 })
        expect.equal(total(bench.landed), ledger)
    end)

    spec.test("conservation: a hole is known, and is exactly what the sum lacks", function(expect)
        local bench = createAuditBench({ batchEvents = 10 })
        local ledger = 0
        for index = 1, 100 do
            ledger += index
            bench.sink(if index == 50 then "raise" else "ok")
            bench.apply(1234567890, index)
            bench.ports.advance(0)
        end
        bench.ports.advance(PERIOD)
        local seen: { [number]: boolean } = {}
        for _, batch in bench.landed do
            seen[batch.sequence] = true
        end
        local missing: { number } = {}
        for sequence = 1, 10 do
            if not seen[sequence] then
                table.insert(missing, sequence)
            end
        end
        expect.equal(missing, { 5 }, "the collector counts the hole from the sequence")
        expect.equal(ledger - total(bench.landed), total({ bench.received[5] }))
        expect.equal(bench.audit.stats().lostEvents, 10)
    end)
end
