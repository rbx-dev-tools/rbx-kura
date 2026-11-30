-- What the engine and the service make of a string that is not UTF-8 (docs/values.md, section 1):
-- utf8.len, HttpService:JSONEncode, and a SetAsync and an UpdateAsync of the string, each noted
-- (raised, refused, or stored and read back the same or altered). A game needs to know because a
-- save that fails on such a string, while the other side of a trade saves, duplicates the value;
-- the library refuses the string at the edit instead (isStorable, through checkSlice).
--
-- Checked: utf8.len refuses every invalid sequence and accepts a NUL byte, as in Lune, so the check
-- of isStorable is the same on the engine. What the encoder and the store do is only noted, and
-- so are the JSONEncode texts of strings with characters to escape, which the size estimated with
-- no encoder assumes are standard JSON (estimateBytes).
local ConformanceTypes = require("../ConformanceTypes")
local StringFormat = require("../strings/StringFormat")
local hexOf = require("../buffers/hexOf")

local HEX_BYTES = 24

local function firstLine(problem: unknown): string
    local text = tostring(problem)
    return string.sub(string.match(text, "^[^\n]*") or text, 1, 120)
end

local function describe(back: unknown, given: string): string
    if back == given then
        return "read back the same"
    elseif type(back) == "string" then
        return `read back altered: {#back} bytes, {hexOf(back, HEX_BYTES)}`
    end
    return `read back a {typeof(back)}`
end

local case: ConformanceTypes.Case = {
    name = "a string that is not UTF-8 is refused by utf8.len, and noted through JSONEncode and the store",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local function try(name: string, text: string, invalid: boolean)
            local length = utf8.len(text)
            if invalid then
                expect.equal(length, nil, `utf8.len refuses the {name}`)
            else
                expect.truthy(length ~= nil, `utf8.len accepts the {name}`)
            end
            local encoded, json = pcall(harness.encoding.encodeJson, text)
            local key = harness.key(`utf8_{#text}_{hexOf(text, 8)}`)
            local set, setProblem = pcall(function()
                store:SetAsync(key, text)
            end)
            local setNote = if set then describe(store:GetAsync(key), text) else `raised {firstLine(setProblem)}`
            local updated, updateProblem = pcall(function()
                store:UpdateAsync(key, function()
                    return text, nil, nil
                end)
            end)
            local updateNote = if updated
                then describe(store:GetAsync(key), text)
                else `raised {firstLine(updateProblem)}`
            harness.note(
                `utf8 {name} ({hexOf(text, HEX_BYTES)}): utf8.len {length or "nil"}; JSONEncode `
                    .. (if encoded then `{hexOf(json, HEX_BYTES)}` else `raised {firstLine(json)}`)
                    .. `; SetAsync {setNote}; UpdateAsync {updateNote}`
            )
        end
        for _, sample in StringFormat.INVALID do
            try(sample.name, `a{sample.bytes}z`, true)
        end
        for _, sample in StringFormat.VALID do
            try(sample.name, `a{sample.bytes}z`, false)
        end
        for _, sample in StringFormat.ESCAPES do
            local encoded, json = pcall(harness.encoding.encodeJson, sample.bytes)
            harness.note(
                `escape {sample.name}: JSONEncode `
                    .. (if encoded then `{#json} bytes, {hexOf(json, HEX_BYTES)}` else `raised {firstLine(json)}`)
            )
        end
    end,
}

return case
