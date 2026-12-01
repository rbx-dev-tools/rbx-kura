-- Reads one record of the study from a decoded value of unknown shape (a line a task printed, an
-- entry of a results file) and files it under its kind. Anything that is not a whole record is
-- counted unreadable, not trusted.
local ImmutTypes = require("../ImmutTypes")
local asTable = require("../../../src/libraries/asTable")
local numberField = require("../../fakes/numberField")

local function text(fields: { [unknown]: unknown }, name: string): string?
    local held = fields[name]
    return if typeof(held) == "string" then held else nil
end

local function numbers(value: unknown): { number }
    local list: { number } = {}
    local fields = asTable(value)
    if fields ~= nil then
        for index = 1, #fields do
            local held = fields[index]
            table.insert(list, if typeof(held) == "number" then held else 0)
        end
    end
    return list
end

local function counts(value: unknown): { [string]: number }
    local map: { [string]: number } = {}
    local fields = asTable(value)
    if fields ~= nil then
        for key, held in fields do
            if typeof(key) == "string" and typeof(held) == "number" then
                map[key] = held
            end
        end
    end
    return map
end

local function addRecord(results: ImmutTypes.Results, raw: unknown)
    local fields = asTable(raw)
    local kind = if fields then text(fields, "kind") else nil
    if fields == nil or kind == nil then
        results.unreadable += 1
        return
    end
    local task = numberField(fields, "task", 1)
    local variant = text(fields, "variant") or "plain"
    if kind == "meta" then
        local record: ImmutTypes.MetaRecord = {
            kind = "meta",
            task = task,
            variant = variant,
            luau = text(fields, "luau") or "?",
            rounds = numberField(fields, "rounds", 0),
            items = numberField(fields, "items", 0),
            tables = numberField(fields, "tables", 0),
            buildMs = numberField(fields, "buildMs", 0),
            freezeMs = numberField(fields, "freezeMs", 0),
        }
        table.insert(results.metas, record)
    elseif kind == "probe" then
        local record: ImmutTypes.ProbeRecord =
            { kind = "probe", task = task, variant = variant, seconds = numbers(fields.seconds) }
        table.insert(results.probes, record)
    elseif kind == "shape" and text(fields, "operation") ~= nil then
        local record: ImmutTypes.ShapeRecord = {
            kind = "shape",
            task = task,
            operation = text(fields, "operation") or "?",
            kept = counts(fields.kept),
            seen = counts(fields.seen),
            drafts = numberField(fields, "drafts", 0),
        }
        table.insert(results.shapes, record)
    elseif kind == "time" and text(fields, "row") ~= nil and text(fields, "option") ~= nil then
        local record: ImmutTypes.TimeRecord = {
            kind = "time",
            task = task,
            variant = variant,
            group = text(fields, "group") or "?",
            row = text(fields, "row") or "?",
            option = text(fields, "option") or "?",
            batch = numberField(fields, "batch", 0),
            rounds = numbers(fields.rounds),
            heap = numbers(fields.heap),
        }
        table.insert(results.times, record)
    elseif kind == "check" and text(fields, "what") ~= nil then
        local record: ImmutTypes.CheckRecord = {
            kind = "check",
            task = task,
            variant = variant,
            what = text(fields, "what") or "?",
            ok = fields.ok == true,
            detail = text(fields, "detail") or "",
        }
        table.insert(results.checks, record)
    elseif kind == "end" then
        local record: ImmutTypes.EndRecord = {
            kind = "end",
            task = task,
            seconds = numberField(fields, "seconds", 0),
            stopped = text(fields, "stopped"),
        }
        table.insert(results.ends, record)
    else
        results.unreadable += 1
    end
end

return addRecord
