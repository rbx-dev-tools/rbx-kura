-- Reads the records out of what a task printed and returned: the lines that start with the record
-- prefix, each one JSON. Any other line is the server's own chatter and is ignored. A record that
-- comes twice (printed, then returned) counts once.
local CloudTypes = require("./CloudTypes")
local RealFormat = require("../conformance/real/RealFormat")
local RealTypes = require("../conformance/real/RealTypes")
local asTable = require("../../src/libraries/asTable")
local entries = require("./entries")
local numberField = require("../fakes/numberField")
local serde = require("@lune/serde")

local function text(fields: { [unknown]: unknown }, name: string): string?
    local held = fields[name]
    return if typeof(held) == "string" then held else nil
end

local function readErrors(raw: unknown): { RealTypes.SeenError }
    local errors: { RealTypes.SeenError } = {}
    for _, entry in entries(raw) do
        local fields = asTable(entry)
        local op, message = if fields then text(fields, "op") else nil, if fields then text(fields, "message") else nil
        if op ~= nil and message ~= nil then
            table.insert(errors, { op = op, message = message })
        end
    end
    return errors
end

local function readCase(fields: { [unknown]: unknown }): RealTypes.CaseRecord?
    local name, status = text(fields, "name"), text(fields, "status")
    if name == nil or (status ~= "pass" and status ~= "fail" and status ~= "skipped") then
        return nil
    end
    return {
        kind = "case",
        name = name,
        status = status,
        message = text(fields, "message"),
        seconds = numberField(fields, "seconds", 0),
        errors = readErrors(fields.errors),
    }
end

local function readMeasure(fields: { [unknown]: unknown }): RealTypes.MeasureRecord?
    local name, status = text(fields, "name"), text(fields, "status")
    if name == nil or (status ~= "measured" and status ~= "skipped" and status ~= "failed") then
        return nil
    end
    local held: { [string]: unknown } = {}
    for key, value in entries(fields.fields) do
        if typeof(key) == "string" then
            held[key] = value
        end
    end
    return {
        kind = "measure",
        name = name,
        question = text(fields, "question") or "-",
        fake = text(fields, "fake") or "",
        status = status,
        reading = text(fields, "reading") or "",
        fields = held,
        seconds = numberField(fields, "seconds", 0),
    }
end

local function readNote(fields: { [unknown]: unknown }): RealTypes.NoteRecord?
    local case, said = text(fields, "case"), text(fields, "text")
    if case == nil or said == nil then
        return nil
    end
    return { kind = "note", case = case, text = said }
end

local function parseOutputLines(lines: { string }): CloudTypes.Output
    local output: CloudTypes.Output = { cases = {}, measures = {}, notes = {}, done = false, unreadable = 0 }
    local prefix = RealFormat.RECORD_PREFIX
    local seen: { [string]: boolean } = {}

    for _, line in lines do
        local at = string.find(line, prefix, 1, true)
        if at == nil then
            continue
        end
        local json = string.sub(line, at + #prefix)
        if seen[json] then
            continue
        end
        seen[json] = true

        local ok, decoded = pcall(serde.decode, "json" :: "json", json)
        local fields = if ok then asTable(decoded) else nil
        local kind = if fields then text(fields, "kind") else nil
        local case = if fields and kind == "case" then readCase(fields) else nil
        local measure = if fields and kind == "measure" then readMeasure(fields) else nil
        local note = if fields and kind == "note" then readNote(fields) else nil
        if case ~= nil then
            table.insert(output.cases, case)
        elseif measure ~= nil then
            table.insert(output.measures, measure)
        elseif note ~= nil then
            table.insert(output.notes, note)
        elseif kind == "done" then
            output.done = true
        else
            output.unreadable += 1
        end
    end
    return output
end

return parseOutputLines
