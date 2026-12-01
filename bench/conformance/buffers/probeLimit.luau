-- Where the size limit of a value bites, for buffers: which writes are refused around the point
-- where the JSONEncode length of the value reaches `limit` (the shortest JSON refused, measured on
-- the real service: run gh-46513061746-1). Notes every write. For incompressible bytes: the largest
-- buffer whose JSON fits and the next one, then, while the service keeps accepting, larger ones
-- until a refusal, and the gap halved. For compressible bytes: zeros whose
-- raw size alone is past the limit, and packed records on both sides of the limit once compressed.
-- Returns every write it made.
local BufferFormat = require("./BufferFormat")
local BufferTypes = require("./BufferTypes")
local ConformanceTypes = require("../ConformanceTypes")
local findLength = require("./findLength")
local makeContent = require("./makeContent")

local function probeLimit(harness: ConformanceTypes.Harness, limit: number): { BufferTypes.Attempt }
    local store = harness.store("a")
    local encoding = harness.encoding
    local started = harness.serviceMs()
    local most = BufferFormat.MAX_RAW_FACTOR * limit
    local streams: { [string]: buffer } = {}
    local attempts: { BufferTypes.Attempt } = {}

    local function slice(kind: string, length: number): buffer
        local stream = streams[kind]
        if stream == nil or buffer.len(stream) < length then
            stream = makeContent(kind, math.max(length, if kind == "zeros" then 0 else most))
            streams[kind] = stream
        end
        local bytes = buffer.create(length)
        buffer.copy(bytes, 0, stream, 0, length)
        return bytes
    end
    local function jsonOf(kind: string): (length: number) -> number
        return function(length: number): number
            return #encoding.encodeJson(slice(kind, length))
        end
    end
    local function canWrite(): boolean
        return #attempts < BufferFormat.LIMIT_WRITES
            and (harness.serviceMs() - started) / 1000 < BufferFormat.LIMIT_SECONDS
    end
    local function write(kind: string, length: number): boolean
        local bytes = slice(kind, length)
        local json = #encoding.encodeJson(bytes)
        local ok, problem = pcall(function()
            store:SetAsync(harness.key(`buffersLimit{#attempts + 1}`), bytes)
        end)
        local attempt: BufferTypes.Attempt = {
            kind = kind,
            bytes = length,
            json = json,
            accepted = ok,
            error = if ok then nil else string.sub(tostring(problem), 1, 160),
        }
        table.insert(attempts, attempt)
        harness.note(
            `limit {limit}: {kind} {length} bytes, json {json}: {if ok then "accepted" else "refused"}`
                .. (if attempt.error then ` ({attempt.error})` else "")
        )
        return ok
    end

    -- Incompressible bytes.
    local fits, fitsJson, over, overJson = findLength(jsonOf("random"), limit - 1, 3 * limit // 4, most)
    harness.note(`random: json {fitsJson} at {fits} bytes, {overJson or "-"} at {over or "-"} bytes`)
    local accepted = fits
    local refused: number? = nil
    if write("random", fits) and over ~= nil and canWrite() then
        local step = BufferFormat.FIRST_STEP_BYTES
        local length = over
        while canWrite() and length <= most do
            if write("random", length) then
                accepted = length
                step *= BufferFormat.STEP_GROWTH
                length = math.min(most, length + step)
            else
                refused = length
                break
            end
        end
        local top = refused
        while top ~= nil and top - accepted > 1 and canWrite() do
            local middle = (accepted + top) // 2
            if write("random", middle) then
                accepted = middle
            else
                top = middle
            end
        end
        refused = top
    end
    harness.note(`random: largest accepted {accepted} bytes, smallest refused {refused or "-"} bytes`)

    -- Compressible bytes.
    if canWrite() then
        write("zeros", limit + limit // 2)
    end
    local packedFits, _, packedOver = findLength(jsonOf("packed"), limit - 1, limit, most)
    if canWrite() then
        write("packed", packedFits)
    end
    if packedOver ~= nil and canWrite() then
        write("packed", packedOver)
    end
    return attempts
end

return probeLimit
