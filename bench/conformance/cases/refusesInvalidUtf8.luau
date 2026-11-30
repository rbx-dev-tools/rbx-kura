-- What the engine and the service make of a string that is not UTF-8 (docs/values.md, section 1):
-- utf8.len, HttpService:JSONEncode, and a SetAsync and an UpdateAsync of the string, each noted
-- (raised, refused, or stored and read back the same or altered). A game needs to know because a
-- save that fails on such a string, while the other side of a trade saves, duplicates the value;
-- the library refuses the string at the edit instead (isStorable, through checkSlice).
--
-- Checked, as run gh-46517916898-1 measured on the real service: utf8.len refuses every invalid
-- sequence and accepts a NUL byte, as in Lune, so the check of isStorable is the same on the
-- engine; JSONEncode raises on an invalid string, and SetAsync and UpdateAsync raise error 104 and
-- store nothing; a valid string, NUL byte included, reads back the same; and JSONEncode writes the
-- escapes of StringFormat.ESCAPES, which the size estimated with no encoder counts (estimateBytes).
-- Every text is still noted.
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
    name = "a string that is not UTF-8 is refused by utf8.len, JSONEncode and the store, with error 104",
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
            if invalid then
                expect.equal(encoded, false, `JSONEncode raises on the {name}`)
                local function refused(call: string, ok: boolean, problem: unknown)
                    expect.equal(ok, false, `{call} refuses the {name}`)
                    local code = string.sub(tostring(problem), 1, #StringFormat.REFUSED_CODE)
                    expect.equal(code, StringFormat.REFUSED_CODE, `{call} refuses the {name} with 104`)
                end
                refused("SetAsync", set, setProblem)
                refused("UpdateAsync", updated, updateProblem)
                expect.equal(store:GetAsync(key), nil, `nothing is stored for the {name}`)
            else
                expect.equal(encoded, true, `JSONEncode writes the {name}`)
                expect.equal(setNote, "read back the same", `SetAsync keeps the {name}`)
                expect.equal(updateNote, "read back the same", `UpdateAsync keeps the {name}`)
            end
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
        local function escape(name: string, bytes: string, expected: string?)
            local encoded, json = pcall(harness.encoding.encodeJson, bytes)
            if expected ~= nil then
                expect.equal(if encoded then json else nil, expected, `JSONEncode writes the {name}`)
            end
            harness.note(
                `escape {name}: JSONEncode `
                    .. (if encoded then `{#json} bytes, {hexOf(json, HEX_BYTES)}` else `raised {firstLine(json)}`)
            )
        end
        for _, sample in StringFormat.ESCAPES do
            escape(sample.name, sample.bytes, sample.json)
        end
        for _, sample in StringFormat.NOTED_ESCAPES do
            escape(sample.name, sample.bytes, nil)
        end
    end,
}

return case
