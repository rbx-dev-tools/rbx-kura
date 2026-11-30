-- An assertion helper with the shape of the specs' one that never raises: every check is written
-- down, held or not, with what was seen. Run through it, the Luau table case reports each of its
-- facts on its own instead of stopping at the first that does not hold, which is what a
-- comparison of two runtimes needs.
local ImmutTypes = require("../ImmutTypes")
local SpecTypes = require("../../spec/SpecTypes")
local stableEncode = require("../../fakes/stableEncode")

local DETAIL_LENGTH = 200

local function describe(value: unknown): string
    local ok, text = pcall(stableEncode, value)
    return string.sub(if ok then text else typeof(value), 1, DETAIL_LENGTH)
end

local function createRecordingExpect(into: { ImmutTypes.Check }): SpecTypes.Expect
    local function record(what: string?, ok: boolean, detail: string)
        table.insert(into, { what = what or "value", ok = ok, detail = detail })
    end
    return {
        equal = function(actual: unknown, expected: unknown, what: string?)
            record(what, actual == expected or describe(actual) == describe(expected), describe(actual))
        end,
        truthy = function(value: unknown, what: string?)
            record(what, not not value, describe(value))
        end,
        near = function(actual: number, expected: number, tolerance: number, what: string?)
            record(what, math.abs(actual - expected) <= tolerance, tostring(actual))
        end,
        fails = function(fn: () -> (), what: string?): string
            local message: string? = nil
            local ok = xpcall(fn, function(problem: unknown)
                message = tostring(problem)
            end)
            local text = message or ""
            -- without the place of the error, which differs from one runtime to the other
            local bare = string.gsub(text, "^[^\n]-:%d+: ", "")
            record(what, not ok, if ok then "no error" else string.sub(bare, 1, DETAIL_LENGTH))
            return text
        end,
    }
end

return createRecordingExpect
