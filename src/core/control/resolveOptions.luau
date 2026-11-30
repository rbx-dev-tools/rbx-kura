-- The settings in force for an instance, or for one slice of it (design 18.1, requirements C1, C2,
-- C4): the only reader of options. A slice's setting wins over the instance's where the option
-- takes the slice scope; an option nobody set has its default. In Studio and under the test world a
-- forced check is on whatever the game set, and turning it off warns once per name and instance.
-- A value of the wrong kind raises: a setting is never silently replaced by its default.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local asTable = require("../../libraries/asTable")
local takesScope = require("./takesScope")

type Value = boolean | number | ControlTypes.Mode

local function checked(name: string, option: ControlTypes.Option, value: unknown): Value
    if option.kind == "boolean" and type(value) == "boolean" then
        return value
    elseif option.kind == "number" and type(value) == "number" and value > 0 and value < math.huge then
        return value
    elseif option.kind == "mode" and (value == "session" or value == "unlocked") then
        return value
    end
    error(`the option "{name}" takes a {option.kind}, not {tostring(value)}`, 0)
end

local function resolveOptions(
    instance: unknown,
    slice: unknown?,
    environment: ControlTypes.Environment,
    warned: { [string]: boolean },
    warn: (message: string) -> ()
): ControlTypes.Settings
    local instanceFields = asTable(instance) or {}
    local sliceFields = asTable(slice)
    local values: { [string]: Value } = {}
    for name, option in ControlFormat.OPTIONS do
        local given: unknown = nil
        if sliceFields ~= nil and takesScope(option, "slice") then
            given = sliceFields[name]
        end
        if given == nil then
            given = instanceFields[name]
        end
        local value: Value = if given == nil then option.default else checked(name, option, given)
        if option.development == "forced" and environment ~= "live" then
            if value ~= ControlFormat.FORCED_VALUE and given ~= nil and not warned[name] then
                warned[name] = true
                warn(
                    `the option {name} = {tostring(given)} is ignored in {environment}: this check stays on there (C4)`
                )
            end
            value = ControlFormat.FORCED_VALUE
        end
        values[name] = value
    end

    local function flag(name: string): boolean
        local value = values[name]
        return if type(value) == "boolean" then value else false
    end
    local function amount(name: string): number
        local value = values[name]
        return if type(value) == "number" then value else 0
    end
    local mode: ControlTypes.Mode = if values.mode == "unlocked" then "unlocked" else "session"
    return {
        mode = mode,
        freshReadBeforeWrite = flag("freshReadBeforeWrite"),
        freezeValues = flag("freezeValues"),
        strictUpdates = flag("strictUpdates"),
        maxBytes = amount("maxBytes"),
        debug = flag("debug"),
    }
end

return resolveOptions
