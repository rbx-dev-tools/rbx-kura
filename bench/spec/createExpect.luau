-- The assertion helper handed to every spec and conformance case. Plain Luau only: no Lune and no
-- Roblox API, so a runner on a Roblox server can use it as it is.
local SpecTypes = require("./SpecTypes")
local stableEncode = require("../fakes/stableEncode")

local function describe(value: unknown): string
    local ok, text = pcall(stableEncode, value)
    return if ok then text else tostring(value)
end

local function createExpect(): SpecTypes.Expect
    return {
        equal = function(actual: unknown, expected: unknown, what: string?)
            if actual ~= expected and describe(actual) ~= describe(expected) then
                error(`{what or "value"}: expected {describe(expected)}, got {describe(actual)}`, 2)
            end
        end,
        truthy = function(value: unknown, what: string?)
            if not value then
                error(`{what or "value"}: expected a truthy value, got {tostring(value)}`, 2)
            end
        end,
        near = function(actual: number, expected: number, tolerance: number, what: string?)
            if math.abs(actual - expected) > tolerance then
                error(`{what or "value"}: expected {expected} within {tolerance}, got {actual}`, 2)
            end
        end,
        fails = function(fn: () -> (), what: string?): string
            local message: string? = nil
            local ok = xpcall(fn, function(problem: unknown)
                message = tostring(problem)
            end)
            if ok then
                error(`{what or "call"}: expected an error, got none`, 2)
            end
            return message or ""
        end,
    }
end

return createExpect
