-- What the Luau execution task runs on the Roblox server: the measurements that need the runner's
-- outside writes while they last, every conformance case, then the other measurements.
--
-- Each result is one record, printed as one line of JSON behind a prefix, so the runner reads them
-- from the task's logs even when the task is stopped half way. The same lines are returned, for a
-- runner that finds no log.
-- What a case reports while it runs (`Harness.note`) is a record of its own, sent at once, so a
-- case that fails or never returns still gives its measures.
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")
local conformanceCases = require("../conformanceCases")
local createRealHarness = require("./createRealHarness")
local measurementList = require("./measurementList")
local ownStoreName = require("./ownStoreName")
local runCase = require("./runCase")
local runMeasurement = require("./runMeasurement")
local storeName = require("./storeName")

local function runOnServer(engine: RealTypes.Engine, options: RealTypes.Options): string
    local started = engine.clock()
    local lines: { string } = {}

    local function emit(record: RealTypes.Record)
        local line = RealFormat.RECORD_PREFIX .. engine.encode(record)
        table.insert(lines, line)
        engine.print(line)
    end

    local probes = storeName(options.runId, RealFormat.PURPOSE_PROBES)
    local context: RealTypes.MeasureContext = {
        engine = engine,
        options = options,
        store = engine.getDataStore(probes),
        storeName = probes,
        outside = { tried = false, seen = false },
        started = started,
    }
    for _, measurement in measurementList.beforeCases do
        emit(runMeasurement(context, measurement))
    end

    local errors: { RealTypes.SeenError } = {}
    local current = ""
    local harness = createRealHarness(
        engine,
        storeName(options.runId, RealFormat.PURPOSE_CASES),
        function(index: number): string
            return ownStoreName(options.runId, index)
        end,
        function(op: string, message: string)
            table.insert(errors, { op = op, message = string.sub(message, 1, RealFormat.MESSAGE_LENGTH) })
        end,
        function(text: string)
            emit({ kind = "note", case = current, text = string.sub(text, 1, RealFormat.NOTE_LENGTH) })
        end
    )
    for _, case in conformanceCases do
        table.clear(errors)
        current = case.name
        emit(runCase(engine, harness, case, errors))
    end

    for _, measurement in measurementList.afterCases do
        emit(runMeasurement(context, measurement))
    end

    emit({ kind = "done", seconds = math.floor((engine.clock() - started) * 10 + 0.5) / 10 })
    return table.concat(lines, "\n")
end

return runOnServer
