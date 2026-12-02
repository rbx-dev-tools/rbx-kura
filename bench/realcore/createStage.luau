-- What a role plays its scenarios on: one instance of the core over the wired ports of its
-- server, the one slice of the run, the marks, and the calls that send an event with what the
-- core answered. Every signal of the core becomes an event too, with the wall clock and the local
-- clock of the moment it fired, and everything the core reports (a warning, a counter, a defect)
-- goes the same way.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SharedFormat = require("../../src/modules/shared/SharedFormat")
local buildName = require("../../src/core/naming/buildName")
local createPlayerData = require("../../src/core/store/createPlayerData")
local createShared = require("../../src/modules/shared/createShared")
local createStageTrade = require("./createStageTrade")
local createSync = require("./createSync")
local createWire = require("./createWire")
local describeRecord = require("./describeRecord")

type Id = CoreRunTypes.Id
type Fields = CoreRunTypes.Fields
type Heard = { name: string, id: Id, value: string }

-- Between two looks at the signals heard so far.
local SIGNAL_POLL_SECONDS = 0.1
-- The most saves `settle` makes.
local SETTLE_TRIES = 3

local function round(seconds: number): number
    return math.floor(seconds * 1000 + 0.5) / 1000
end

local function createStage(
    engine: CoreRunTypes.Engine,
    options: CoreRunTypes.Options,
    lines: { string }
): CoreRunTypes.Stage
    local services = engine.services
    local clocks, tasks = services.clocks, services.tasks
    local started = clocks.clock()
    local sent = 0

    local function emit(scenario: string, name: string, fields: Fields)
        sent += 1
        local event: CoreRunTypes.Event = {
            kind = "event",
            role = options.role,
            scenario = scenario,
            name = name,
            n = sent,
            at = engine.nowMs(),
            t = round(clocks.clock() - started),
            fields = fields,
        }
        local line = CoreRunFormat.RECORD_PREFIX .. engine.encode(event)
        table.insert(lines, line)
        engine.print(line)
    end

    local function cutText(message: string): string
        return string.sub(message, 1, CoreRunFormat.MESSAGE_LENGTH)
    end

    -- The ports the core gets: those of the server, with its reports turned into events.
    local reporting: ServiceTypes.Services = {
        dataStores = services.dataStores,
        clocks = clocks,
        tasks = tasks,
        server = services.server,
        random = services.random,
        report = {
            warn = function(message: string)
                emit(CoreRunFormat.RUN, "report.warn", { message = cutText(message) })
            end,
            fail = function(message: string)
                emit(CoreRunFormat.RUN, "report.fail", { message = cutText(message) })
            end,
            count = function(name: string, amount: number)
                emit(CoreRunFormat.RUN, "report.count", { name = name, amount = amount })
            end,
        },
        players = services.players,
        messaging = services.messaging,
        -- Only the role of the budget measurement lets its core read the budget (E3).
        budget = if CoreRunFormat.BUDGET_ROLES[options.role] then services.budget else nil,
    }
    local wire = createWire(reporting)
    local playerData = createPlayerData({
        services = wire.services,
        game = CoreRunFormat.GAME,
        dataVersion = CoreRunFormat.DATA_VERSION,
        environment = "test",
        testRun = options.runId,
        budgetReserve = if CoreRunFormat.BUDGET_ROLES[options.role] then CoreRunFormat.BUDGET_RESERVE else nil,
    })
    local default: CoreRunTypes.Progress = { coins = 0, visits = {} }
    local progress = playerData.slice({ key = CoreRunFormat.SLICE_KEY, default = default })
    -- The `unlocked` mode (C3) on the same services and store: its records hold no owner.
    local unlocked = createPlayerData({
        services = wire.services,
        game = CoreRunFormat.GAME,
        dataVersion = CoreRunFormat.DATA_VERSION,
        environment = "test",
        testRun = options.runId,
        mode = "unlocked",
    })
    local settings = unlocked.slice<<CoreRunTypes.Settings>>({
        key = CoreRunFormat.SETTINGS_KEY,
        default = { volume = 0, by = "" },
    })
    -- Before any record is loaded, as every module (design 34).
    local counter = createShared(playerData, {
        kind = CoreRunFormat.SHARED_KIND,
        default = { count = 0 } :: CoreRunTypes.Counter,
        flushSeconds = CoreRunFormat.SHARED_FLUSH_SECONDS,
        readSeconds = CoreRunFormat.SHARED_READ_SECONDS,
    })
    local hatch = counter.operation({
        name = "Counter.add",
        run = function(data, _: nil)
            data.count += 1
            return data, nil
        end,
    })
    local trade = if options.role == CoreRunFormat.TRADE_ROLE
        then createStageTrade(playerData, progress, services)
        else nil

    local naming: NamingTypes.Context = {
        game = CoreRunFormat.GAME,
        environment = "test",
        dataVersion = CoreRunFormat.DATA_VERSION,
        testRun = options.runId,
    }
    local sync = createSync(engine, buildName(naming, CoreRunFormat.SYNC_KIND, nil, false).store)
    local counterName = buildName(
        naming,
        SharedFormat.STORE_PREFIX .. CoreRunFormat.SHARED_KIND,
        { kind = "world", id = CoreRunFormat.SHARED_ID },
        false
    )

    local scenarios: { [Id]: string } =
        { [CoreRunFormat.WORLD_ID] = "handoff", [CoreRunFormat.TRADE_WORLD_ID] = "trade" }
    for scenario, userId in CoreRunFormat.PLAYERS do
        scenarios[userId] = scenario
    end
    for _, first in CoreRunFormat.RENEWAL_FIRST_ID do
        for index = 0, CoreRunFormat.RENEWAL_RECORDS - 1 do
            scenarios[first + index] = CoreRunFormat.RENEWALS
        end
    end
    for index = 0, CoreRunFormat.BUDGET_RECORDS - 1 do
        scenarios[CoreRunFormat.BUDGET_FIRST_ID + index] = CoreRunFormat.BUDGET_HOLD
    end
    local function scenarioOf(id: Id): string
        return scenarios[id] or CoreRunFormat.RUN
    end
    local function recordOf(id: Id): string
        return if type(id) == "number" then "player" else "world"
    end

    local heard: { Heard } = {}
    local function hear(name: string, id: Id, value: string, revision: number?)
        table.insert(heard, { name = name, id = id, value = value })
        -- The id tells the records of one scenario apart: made-up ids, no player is involved.
        emit(
            scenarioOf(id),
            `signal.{name}`,
            { record = recordOf(id), id = tostring(id), value = value, revision = revision }
        )
    end
    local signals = playerData.signals
    signals.loaded.connect(function(id: Id)
        hear("loaded", id, "loaded", nil)
    end)
    signals.saved.connect(function(id: Id, outcome: PlayerDataTypes.SaveOutcome, revision: number)
        hear("saved", id, outcome, revision)
    end)
    signals.saveResolved.connect(function(id: Id, revision: number, outcome: PlayerDataTypes.SaveOutcome)
        hear("saveResolved", id, outcome, revision)
    end)
    signals.canMoveValueChanged.connect(function(id: Id, open: boolean)
        hear("canMoveValueChanged", id, if open then "open" else "closed", nil)
    end)
    signals.sessionLost.connect(function(id: Id)
        hear("sessionLost", id, "lost", nil)
    end)
    signals.released.connect(function(id: Id, how: string)
        hear("released", id, how, nil)
    end)

    local function read(id: Id): CoreRunTypes.Progress?
        return playerData.read(id, progress)
    end

    local function load(scenario: string, id: Id): PlayerDataTypes.Session?
        local before = clocks.clock()
        local result = playerData.loadAsync(id)
        local seconds = round(clocks.clock() - before)
        if not result.ok then
            emit(scenario, "load", { record = recordOf(id), ok = false, reason = result.reason, seconds = seconds })
            return nil
        end
        local data = read(id)
        emit(scenario, "load", {
            record = recordOf(id),
            ok = true,
            seconds = seconds,
            coins = if data then data.coins else nil,
            visits = if data then data.visits else nil,
            canMoveValue = playerData.canMoveValue(id),
        })
        return result.value
    end

    local function save(scenario: string, id: Id): string
        local before = clocks.clock()
        local outcome = playerData.saveAsync(id)
        emit(scenario, "save", {
            record = recordOf(id),
            outcome = outcome,
            seconds = round(clocks.clock() - before),
            canMoveValue = playerData.canMoveValue(id),
        })
        return outcome
    end

    local function settle(scenario: string, id: Id): string
        local outcome = save(scenario, id)
        for _ = 2, SETTLE_TRIES do
            if outcome == "Saved" or outcome == "NotOwned" then
                break
            end
            tasks.wait(1)
            outcome = save(scenario, id)
        end
        return outcome
    end

    local function release(scenario: string, session: PlayerDataTypes.Session): string
        local before = clocks.clock()
        local outcome = playerData.releaseAsync(session)
        emit(
            scenario,
            "release",
            { record = recordOf(session.id), outcome = outcome, seconds = round(clocks.clock() - before) }
        )
        return outcome
    end

    local function add(id: Id, coins: number, visit: string?): boolean
        local result = progress.update(id, function(data: CoreRunTypes.Progress): CoreRunTypes.Progress?
            local visits = table.clone(data.visits)
            if visit ~= nil then
                table.insert(visits, visit)
            end
            return { coins = data.coins + coins, visits = visits }
        end)
        return result.ok
    end

    local function snapshot(scenario: string, label: string, id: Id)
        local name = playerData.nameOf(id)
        -- Past the wire: the eye of the run is never cut off.
        local ok, value, info = pcall(services.dataStores.getFresh, name.store, name.key)
        local fields: Fields = if ok then describeRecord(value, info) else { present = false, readable = false }
        fields.label = label
        fields.record = recordOf(id)
        fields.read = ok
        emit(scenario, "snapshot", fields)
    end

    local function awaitSignal(name: string, id: Id, seconds: number, value: string?): boolean
        local stop = clocks.clock() + seconds
        while true do
            for _, signal in heard do
                if signal.name == name and signal.id == id and (value == nil or signal.value == value) then
                    return true
                end
            end
            if clocks.clock() >= stop then
                return false
            end
            tasks.wait(SIGNAL_POLL_SECONDS)
        end
    end

    return {
        role = options.role,
        engine = engine,
        playerData = playerData,
        progress = progress,
        unlocked = unlocked,
        settings = settings,
        wire = wire,
        sync = sync,
        emit = emit,
        elapsed = function(): number
            return clocks.clock() - started
        end,
        left = function(): number
            return CoreRunFormat.TASK_BUDGET_SECONDS - (clocks.clock() - started)
        end,
        wait = function(seconds: number)
            tasks.wait(seconds)
        end,
        budget = function(requestType: string): number?
            local budget = engine.budget
            return if budget ~= nil then budget(requestType) else nil
        end,
        load = load,
        save = save,
        settle = settle,
        release = release,
        add = add,
        read = read,
        snapshot = snapshot,
        awaitSignal = awaitSignal,
        counter = counter,
        hatch = hatch,
        counterName = counterName,
        trade = trade,
    }
end

return createStage
