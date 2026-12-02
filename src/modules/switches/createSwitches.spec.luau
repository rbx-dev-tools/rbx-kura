local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local SwitchFormat = require("./SwitchFormat")
local SwitchTypes = require("./SwitchTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createManualPorts = require("../createManualPorts")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")
local createSwitches = require("./createSwitches")
local watchPlugins = require("../../testing/watchPlugins")

local POLL = SwitchFormat.SWITCH_POLL_SECONDS
local STALE = SwitchFormat.SWITCH_STALE_SECONDS
local SESSION: PlayerDataTypes.Session = { id = 1234567890, sessionId = "job#1", record = "player/u1234567890" }

-- The switches key, as the service holds it: what a tool wrote, how long a read takes and
-- whether it fails. A read answers with the value the key held when it was sent.
type Bench = {
    ports: TestingTypes.ManualPorts,
    switches: SwitchTypes.Switches,
    plugin: PlayerDataTypes.Plugin,
    write: (value: unknown) -> (),
    failing: (failing: boolean) -> (),
    latency: (seconds: number) -> (),
    reads: () -> number,
}

-- `down` makes the reads fail from the first one, and `slow` is how long reads take from the
-- first one: the first read is sent while the module is created.
local function createBench(config: SwitchTypes.Config?, first: unknown, down: boolean?, slow: number?): Bench
    local ports = createManualPorts()
    local value: unknown = first
    local failing, latency, reads = down == true, slow or 0.25, 0
    local playerData, plugins = watchPlugins(createPlayerData({
        services = createMemoryWorld().server("job"),
        game = "mygame",
        dataVersion = 1,
        environment = "test",
    }))
    local switches = createSwitches(playerData, {
        read = function(): unknown
            reads += 1
            local held, fails = value, failing
            ports.tasks.wait(latency)
            if fails then
                error("the data store is down")
            end
            return held
        end,
        clock = ports.clocks.clock,
        time = ports.clocks.time,
        spawn = ports.tasks.spawn,
        wait = ports.tasks.wait,
        warn = ports.report.warn,
        count = ports.report.count,
    }, config)
    return {
        ports = ports,
        switches = switches,
        plugin = plugins[1],
        write = function(written: unknown)
            value = written
        end,
        failing = function(fails: boolean)
            failing = fails
        end,
        latency = function(seconds: number)
            latency = seconds
        end,
        reads = function(): number
            return reads
        end,
    }
end

local function blocked(bench: Bench): string?
    local moveBlocked = bench.plugin.moveBlocked
    return if moveBlocked ~= nil then moveBlocked(SESSION, nil) else "no moveBlocked"
end

return function(spec: SpecTypes.Spec)
    spec.test("every switch is closed until the first read answers", function(expect)
        local bench = createBench(nil, { shop = true })
        expect.equal(bench.switches.get("shop"), false)
        expect.equal(bench.switches.readable(), false)
        expect.equal(bench.switches.age(), nil)
        bench.ports.advance(0.25)
        expect.equal(bench.switches.get("shop"), true)
        expect.equal(bench.switches.readable(), true)
        expect.equal(bench.switches.get("trades"), false, "a name nobody set")
    end)

    spec.test("an absent key means the defaults of the game", function(expect)
        local bench = createBench({ defaults = { shop = true, gifts = false } }, nil)
        bench.ports.advance(1)
        expect.equal(bench.switches.get("shop"), true)
        expect.equal(bench.switches.get("gifts"), false)
        bench.write({ shop = false })
        bench.ports.advance(POLL)
        expect.equal(bench.switches.get("shop"), false)
    end)

    spec.test("a read that fails at start leaves everything closed, and is tried again sooner", function(expect)
        local bench = createBench(nil, { shop = true }, true)
        bench.ports.advance(SwitchFormat.SWITCH_RETRY_SECONDS * 3 + 1)
        expect.equal(bench.switches.get("shop"), false)
        expect.equal(bench.reads(), 4)
        expect.equal(bench.ports.counts[SwitchFormat.COUNT_READ_FAILED], 4)
        bench.failing(false)
        bench.ports.advance(SwitchFormat.SWITCH_RETRY_SECONDS)
        expect.equal(bench.switches.get("shop"), true)
    end)

    spec.test("a switch takes effect within one period plus one read", function(expect)
        local worst = 0
        for tenth = 0, POLL * 10, 7 do
            local bench = createBench(nil, { shop = true })
            bench.latency(0.5)
            bench.ports.advance(POLL * 2 + tenth / 10)
            expect.equal(bench.switches.get("shop"), true)
            bench.write({ shop = false })
            local waited = 0
            while bench.switches.get("shop") and waited < POLL * 3 do
                bench.ports.advance(0.1)
                waited += 0.1
            end
            worst = math.max(worst, waited)
        end
        expect.truthy(worst <= POLL + 0.5 + 0.1, `worst delay {worst}`)
        expect.truthy(worst > POLL - 1, `the bound is reached: {worst}`)
    end)

    spec.test("without a successful read for too long, every switch closes", function(expect)
        local bench = createBench(nil, { shop = true })
        bench.ports.advance(1)
        bench.failing(true)
        bench.ports.advance(STALE - 5)
        expect.equal(bench.switches.get("shop"), true, "three failed reads are not an outage")
        bench.ports.advance(5)
        expect.equal(bench.switches.get("shop"), false)
        expect.equal(bench.switches.readable(), false)
        bench.failing(false)
        bench.ports.advance(SwitchFormat.SWITCH_RETRY_SECONDS + 1)
        expect.equal(bench.switches.get("shop"), true, "open again with the first read")
        expect.equal(bench.ports.counts[SwitchFormat.COUNT_UNREADABLE], 1)
    end)

    spec.test("the age counts from the instant the read was sent", function(expect)
        local bench = createBench(nil, { shop = true }, false, 10)
        bench.ports.advance(10)
        local age = bench.switches.age()
        expect.truthy(age ~= nil and age >= 10, "ten seconds old when it answers")
    end)

    spec.test("a clock that stopped does not hide the age", function(expect)
        local bench = createBench(nil, { shop = true })
        bench.ports.advance(1)
        expect.equal(bench.switches.get("shop"), true)
        -- The server was frozen: its os.clock did not move, its os.time did. No thread ran.
        bench.ports.jump("time", STALE + 1)
        expect.equal(bench.switches.get("shop"), false)
        expect.equal(blocked(bench), "Closed")
    end)

    spec.test("a stored value that is not a table of switches changes nothing and is counted", function(expect)
        local bench = createBench(nil, { shop = true })
        bench.ports.advance(1)
        bench.write("off")
        bench.ports.advance(POLL)
        expect.equal(bench.switches.get("shop"), true, "the last good read stands")
        expect.equal(bench.ports.counts[SwitchFormat.COUNT_READ_INVALID], 1)
        bench.ports.advance(STALE)
        expect.equal(bench.switches.get("shop"), false, "until it is too old")
    end)

    spec.test("a read that answers after a later one is dropped", function(expect)
        -- The first read takes thirty-eight seconds and holds the value of its send.
        local bench = createBench(nil, { shop = true }, false, 38)
        bench.ports.advance(1)
        bench.write({ shop = false })
        bench.latency(0.1)
        local done = false
        bench.ports.tasks.spawn(function()
            bench.switches.refresh()
            done = true
        end)
        bench.ports.advance(1)
        expect.equal(done, true)
        expect.equal(bench.switches.readable(), true)
        expect.equal(bench.switches.get("shop"), false)
        bench.ports.advance(37)
        expect.equal(bench.reads(), 4, "the first read has answered, and no later one since")
        expect.equal(bench.switches.get("shop"), false, "its old value is dropped")
    end)

    spec.test("a read that never answers does not stop the next one", function(expect)
        local bench = createBench(nil, { shop = true }, false, 100000)
        expect.equal(bench.reads(), 1)
        bench.latency(0.25)
        bench.ports.advance(SwitchFormat.SWITCH_RETRY_SECONDS + 1)
        expect.equal(bench.switches.get("shop"), true)
        expect.equal(bench.reads(), 2)
    end)

    spec.test("listeners hear a switch change, and every switch close when reads stop", function(expect)
        local bench = createBench(nil, { shop = true, trades = false })
        local heard: { string } = {}
        local stop = bench.switches.onChanged(function(name: string, on: boolean)
            table.insert(heard, `{name}={tostring(on)}`)
        end)
        bench.switches.onChanged(function(_name: string, _on: boolean)
            error("a broken listener")
        end)
        bench.ports.advance(1)
        expect.equal(heard, { "shop=true" })
        bench.write({ shop = true, trades = true })
        bench.ports.advance(POLL)
        expect.equal(heard, { "shop=true", "trades=true" })
        bench.failing(true)
        bench.ports.advance(STALE + POLL)
        expect.equal(heard, { "shop=true", "trades=true", "shop=false", "trades=false" })
        stop()
        bench.failing(false)
        bench.ports.advance(POLL)
        expect.equal(#heard, 4, "a listener that left hears nothing")
        expect.equal(bench.switches.get("shop"), true, "a listener that raises stops nothing")
        expect.equal(bench.ports.errors, {})
    end)

    spec.test("readOnly blocks every move of value, and so does a store that cannot be read", function(expect)
        local bench = createBench(nil, { shop = true })
        expect.equal(blocked(bench), "Closed", "before the first read")
        bench.ports.advance(1)
        expect.equal(blocked(bench), nil)
        bench.write({ shop = true, readOnly = true })
        bench.ports.advance(POLL)
        expect.equal(blocked(bench), "Closed", "readOnly")
        bench.write({ shop = true, readOnly = false })
        bench.ports.advance(POLL)
        expect.equal(blocked(bench), nil)
        bench.failing(true)
        bench.ports.advance(STALE + POLL)
        expect.equal(blocked(bench), "Closed", "unreadable")
    end)

    spec.test("a game can let value move while the switches cannot be read", function(expect)
        local bench = createBench({ blockMovesWhenUnreadable = false }, { readOnly = true })
        expect.equal(blocked(bench), nil)
        bench.ports.advance(1)
        expect.equal(blocked(bench), "Closed", "readOnly still closes them")
    end)

    spec.test("the plug-in owns no zone, so every zone is carried through by the core", function(expect)
        local bench = createBench(nil, nil)
        expect.equal(bench.plugin.zones, {})
        expect.equal(bench.plugin.merge, nil)
    end)

    spec.test("a channel is open while the switch of its name is on", function(expect)
        local bench = createBench(nil, { gifts = true, trades = false })
        local allow = bench.plugin.allow
        if allow == nil then
            error("the plug-in answers no channel")
        end
        expect.equal(allow(SESSION, "gifts"), "Closed", "before the first read")
        bench.ports.advance(1)
        expect.equal(allow(SESSION, "gifts"), nil)
        expect.equal(allow(SESSION, "trades"), "Closed")
        expect.equal(allow(SESSION, "deposits"), "Closed", "a name nobody set")
    end)

    spec.test("stop ends the polling", function(expect)
        local bench = createBench(nil, { shop = true })
        bench.ports.advance(1)
        bench.switches.stop()
        bench.ports.advance(POLL * 4)
        expect.equal(bench.reads(), 1)
    end)
end
