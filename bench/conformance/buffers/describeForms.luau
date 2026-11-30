-- How HttpService:JSONEncode writes buffers of each size and content of BufferFormat: the key of
-- the payload, the lengths, the frame header, and the zstd levels of EncodingService that give the
-- same frame. One note per buffer. Checks what holds whatever the level: the object around the
-- payload, a base64 payload that is the bytes, a zbase64 payload that is a zstd frame declaring
-- its size, and JSONDecode giving the bytes back. Returns the levels that matched every frame.
local BufferFormat = require("./BufferFormat")
local ConformanceTypes = require("../ConformanceTypes")
local SpecTypes = require("../../spec/SpecTypes")
local decodeBase64 = require("../../fakes/decodeBase64")
local encodeBase64 = require("../../fakes/encodeBase64")
local hexOf = require("./hexOf")
local makeContent = require("./makeContent")
local matchLevels = require("./matchLevels")
local readForm = require("./readForm")
local readFrameHeader = require("../../fakes/readFrameHeader")

local function listed(levels: { number }): string
    return if #levels == 0 then "none" else table.concat(levels, ",")
end

local function describeForms(harness: ConformanceTypes.Harness, expect: SpecTypes.Expect): { number }
    local encoding = harness.encoding
    local started = harness.serviceMs()
    -- The levels a buffer above ALL_LEVELS_MAX_BYTES is compared with: those that matched last.
    local candidates: { number } = {}
    local matchedAll: { number }? = nil
    for _, size in BufferFormat.SIZES do
        for _, kind in BufferFormat.KINDS do
            local bytes = makeContent(kind, size)
            local text = encoding.encodeJson(bytes)
            local form = readForm(text)
            local label = `{kind} {size}`
            expect.truthy(form.key ~= nil, `{label}: the object around the payload, got {string.sub(text, 1, 60)}`)
            local back = encoding.decodeJson(text)
            expect.truthy(
                type(back) == "buffer" and buffer.tostring(back) == buffer.tostring(bytes),
                `{label}: JSONDecode gives the bytes back`
            )
            local line = `{label}: {form.key or "unknown form"}, json {form.length}, payload {#form.payload}`
            if form.key == "base64" then
                expect.truthy(form.payload == encodeBase64(bytes), `{label}: the payload is the bytes`)
            elseif form.key == "zbase64" then
                local frame = buffer.tostring(decodeBase64(form.payload))
                local header = readFrameHeader(frame)
                expect.truthy(header ~= nil, `{label}: the payload is a zstd frame`)
                if header ~= nil then
                    expect.truthy(header.contentSize == nil or header.contentSize == size, `{label}: its size`)
                    line ..= `, frame {#frame}, header {hexOf(frame, header.length)}` .. `, checksum {header.checksum}, declared {header.contentSize or "-"}`
                end
                local elapsed = (harness.serviceMs() - started) / 1000
                local levels = if size <= BufferFormat.ALL_LEVELS_MAX_BYTES then encoding.levels else candidates
                if #levels == 0 then
                    line ..= ", levels not compared (none matched a smaller buffer)"
                end
                if elapsed > BufferFormat.FORMS_SECONDS then
                    line ..= ", levels not compared (time)"
                elseif #levels > 0 then
                    local match = matchLevels(encoding, bytes, frame, levels)
                    line ..= `, levels exact {listed(match.exact)}, same blocks {listed(match.sameBlocks)}`
                    if #match.refused > 0 then
                        line ..= `, refused {listed(match.refused)}`
                    end
                    local kept: { number } = {}
                    for _, level in match.exact do
                        if matchedAll == nil or table.find(matchedAll, level) then
                            table.insert(kept, level)
                        end
                    end
                    matchedAll = kept
                    candidates = match.exact
                end
            else
                line ..= `, starts {string.sub(text, 1, 60)}`
            end
            if form.key ~= "zbase64" then
                local level = candidates[1] or encoding.levels[1]
                local ok, frame = pcall(encoding.compressZstd, bytes, level)
                if ok and type(frame) == "buffer" then
                    line ..= `, its level {level} zstd frame would be {buffer.len(frame)}`
                end
            end
            harness.note(line)
        end
    end
    local found = matchedAll or {}
    harness.note(`levels matching every compressed buffer: {listed(found)}`)
    return found
end

return describeForms
