-- Where HttpService:JSONEncode switches from base64 to zbase64: every size from 0 to
-- BufferFormat.SWEEP_MAX_BYTES, for each content, noted as runs of sizes per form. Also counts the
-- sizes where the form is not the one the fakes choose (zbase64 when the frame at `level` is at
-- least DataStoreFormat.ZSTD_MIN_GAIN bytes shorter than the bytes), notes the first of them, and
-- returns how many there are over every content.
local BufferFormat = require("./BufferFormat")
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreFormat = require("../../fakes/DataStoreFormat")
local makeContent = require("./makeContent")
local readForm = require("./readForm")

local function sweepThreshold(harness: ConformanceTypes.Harness, level: number): number
    local encoding = harness.encoding
    local mismatches = 0
    for _, kind in BufferFormat.KINDS do
        local whole = makeContent(kind, BufferFormat.SWEEP_MAX_BYTES)
        local runs: { string } = {}
        local runKey: string? = nil
        local runStart = 0
        local differ: { number } = {}
        for size = 0, BufferFormat.SWEEP_MAX_BYTES do
            local bytes = buffer.create(size)
            buffer.copy(bytes, 0, whole, 0, size)
            local key = readForm(encoding.encodeJson(bytes)).key or "unknown"
            if key ~= runKey then
                if runKey ~= nil then
                    table.insert(runs, `{runKey} {runStart}-{size - 1}`)
                end
                runKey, runStart = key, size
            end
            local ok, frame = pcall(encoding.compressZstd, bytes, level)
            local shorter = ok and type(frame) == "buffer" and buffer.len(frame) + DataStoreFormat.ZSTD_MIN_GAIN <= size
            if (key == "zbase64") ~= shorter then
                table.insert(differ, size)
            end
        end
        table.insert(runs, `{runKey} {runStart}-{BufferFormat.SWEEP_MAX_BYTES}`)
        mismatches += #differ
        local first = table.concat(table.move(differ, 1, math.min(#differ, 8), 1, {}), ",")
        harness.note(
            `forms of {kind} by size: {table.concat(runs, "; ")}; not as the rule "zbase64 when the level`
                .. ` {level} frame is at least {DataStoreFormat.ZSTD_MIN_GAIN} bytes shorter" at {#differ} sizes{if #differ
                        > 0
                    then ` ({first}...)`
                    else ""}`
        )
    end
    return mismatches
end

return sweepThreshold
