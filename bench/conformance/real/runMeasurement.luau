-- Makes one measurement and gives its record. A measurement never fails the run: one that throws
-- is recorded as failed with the error, one that cannot be made as skipped with the reason.
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")

local function runMeasurement(
    context: RealTypes.MeasureContext,
    measurement: RealTypes.Measurement
): RealTypes.MeasureRecord
    local engine = context.engine
    local started = engine.clock()

    local function record(
        status: "measured" | "skipped" | "failed",
        reading: string,
        fields: { [string]: unknown }
    ): RealTypes.MeasureRecord
        return {
            kind = "measure",
            name = measurement.name,
            question = measurement.question,
            fake = measurement.fake,
            status = status,
            reading = reading,
            fields = fields,
            seconds = math.floor((engine.clock() - started) * 10 + 0.5) / 10,
        }
    end

    local run = measurement.run
    if run == nil then
        return record("skipped", measurement.skip or "not measured here", {})
    end
    if started - context.started > RealFormat.MEASURE_DEADLINE_SECONDS then
        return record("skipped", "the task had no time left for it", {})
    end

    local measured: RealTypes.Measured? = nil
    local ok, problem = pcall(function()
        measured = run(context)
    end)
    if not ok or measured == nil then
        return record("failed", string.sub(tostring(problem), 1, RealFormat.MESSAGE_LENGTH), {})
    end
    return record(if measured.skipped then "skipped" else "measured", measured.reading, measured.fields)
end

return runMeasurement
