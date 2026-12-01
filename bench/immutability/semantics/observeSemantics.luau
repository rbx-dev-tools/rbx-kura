-- Runs the Luau table case of the conformance suite (freeze, clone, metamethods, the raw table
-- functions) through the recording helper, and gives each of its facts as observed. The case
-- touches no data store; the harness it is handed raises if it ever does.
local ConformanceTypes = require("../../conformance/ConformanceTypes")
local ImmutTypes = require("../ImmutTypes")
local createRecordingExpect = require("./createRecordingExpect")
local luauTableSemantics = require("../../conformance/cases/luauTableSemantics")

local function refuse(): never
    error("the Luau table case uses no data store", 0)
end

local function observeSemantics(): { ImmutTypes.Check }
    local checks: { ImmutTypes.Check } = {}
    local harness: ConformanceTypes.Harness = {
        store = refuse,
        otherStore = refuse,
        listKeys = refuse,
        key = refuse,
        spawn = function(_fn: () -> ())
            refuse()
        end,
        wait = function(_seconds: number)
            refuse()
        end,
        serviceMs = refuse,
        versions = refuse,
        setOptions = refuse,
        getOptions = refuse,
        encoding = {
            encodeJson = refuse,
            decodeJson = refuse,
            compressZstd = refuse,
            levels = {},
        },
        note = function(_text: string) end,
    }
    local problem: string? = nil
    local ok = xpcall(function()
        luauTableSemantics.run(harness, createRecordingExpect(checks))
    end, function(raised: unknown)
        problem = tostring(raised)
    end)
    table.insert(checks, {
        what = "the case ran to its end",
        ok = ok,
        detail = if ok then "yes" else (string.gsub(problem or "", "^[^\n]-:%d+: ", "")),
    })
    return checks
end

return observeSemantics
