-- What the save path of the core costs on a record of one megabyte, on the engine at hand: its
-- JSONEncode, its clock (requirement E7, design 23.5). Nothing is written to a data store.
local RealTypes = require("../RealTypes")
local measureSavePath = require("../measureSavePath")

local RECORD_BYTES = 1024 * 1024

local measurement: RealTypes.Measurement = {
    name = "savePathLargeRecord",
    question = "-",
    fake = "the emulation of JSONEncode is plain Luau: its times say nothing of the engine's",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine = context.engine
        local measured = measureSavePath(engine.encode, engine.clock, function()
            engine.wait(0)
        end, RECORD_BYTES)
        local fields: { [string]: unknown } = {}
        for name, value in measured do
            fields[name] = math.floor(value * 1000 + 0.5) / 1000
        end
        return {
            reading = string.format(
                "on a record of %d bytes: validate %.1f ms, size of a changed record %.1f ms, of an unchanged one "
                    .. "%.3f ms, JSONEncode of the whole %.1f ms, copy %.1f ms, freeze %.1f ms",
                measured.recordBytes,
                measured.validate,
                measured.sizeChanged,
                measured.sizeRenewal,
                measured.encodeWhole,
                measured.copy,
                measured.freeze
            ),
            fields = fields,
        }
    end,
}

return measurement
