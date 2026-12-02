-- The settings in force for an instance, for one slice of it, or for one operation of a slice
-- (design 18.1, requirements C1, C2, C4): the only reader of options. An operation's setting wins
-- over its slice's, and a slice's over the instance's, where the option takes that scope; an
-- option nobody set has its default. In Studio and under the test world a forced check is on
-- whatever the game set, and turning it off warns once per name and instance. A value of the
-- wrong kind raises: a setting is never silently replaced by its default.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local SessionFormat = require("../session/SessionFormat")
local asTable = require("../../libraries/asTable")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local takesScope = require("./takesScope")

type Value =
    boolean
    | number
    | ControlTypes.Mode
    | ControlTypes.Writes
    | ControlTypes.StorageOption
    | ControlTypes.Rollout
    | ControlTypes.UnknownKeys

local function checked(name: string, option: ControlTypes.Option, value: unknown): Value
    local kind: ControlTypes.Kind = option.kind
    if kind == "boolean" then
        if type(value) == "boolean" then
            return value
        end
    elseif kind == "number" then
        if type(value) == "number" and value > 0 and value < math.huge then
            return value
        end
    elseif kind == "share" then
        if type(value) == "number" and value >= 0 and value < 1 then
            return value
        end
    elseif kind == "period" then
        local low, high = SessionFormat.RENEW_PERIOD_MIN_SECONDS, SessionFormat.RENEW_PERIOD_MAX_SECONDS
        if type(value) == "number" and value >= low and value <= high then
            return value
        end
        error(`the option "{name}" takes a number of seconds from {low} to {high}, not {tostring(value)}`, 0)
    elseif kind == "mode" then
        if value == "session" or value == "unlocked" then
            return value
        end
    elseif kind == "writes" then
        if value == "copy" or value == "clone" then
            return value
        end
    elseif kind == "storage" then
        if value == "auto" or value == "roblox" or value == "memory" then
            return value
        end
    elseif kind == "rollout" then
        if value == "atOnce" or value == "twoStep" then
            return value
        end
    elseif kind == "unknownKeys" then
        if value == "keep" or value == "refuse" then
            return value
        end
    else
        return exhaustiveMatch(kind)
    end
    error(`the option "{name}" takes a {kind}, not {tostring(value)}`, 0)
end

local function resolveOptions(
    instance: unknown,
    slice: unknown?,
    operation: unknown?,
    environment: ControlTypes.Environment,
    warned: { [string]: boolean },
    warn: (message: string) -> ()
): ControlTypes.Settings
    local instanceFields = asTable(instance) or {}
    local sliceFields = asTable(slice)
    local operationFields = asTable(operation)
    local values: { [string]: Value } = {}
    for name, option in ControlFormat.OPTIONS do
        local given: unknown = nil
        if operationFields ~= nil and takesScope(option, "operation") then
            given = operationFields[name]
        end
        if given == nil and sliceFields ~= nil and takesScope(option, "slice") then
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
    local writes: ControlTypes.Writes = if values.writes == "clone" then "clone" else "copy"
    local storage: ControlTypes.StorageOption = if values.storage == "roblox"
        then "roblox"
        elseif values.storage == "memory" then "memory"
        else "auto"
    local unknownSlices: ControlTypes.UnknownKeys = if values.unknownSlices == "refuse" then "refuse" else "keep"
    local unknownFields: ControlTypes.UnknownKeys = if values.unknownFields == "refuse" then "refuse" else "keep"
    local rollout: ControlTypes.Rollout = if values.rollout == "twoStep" then "twoStep" else "atOnce"
    return {
        mode = mode,
        freshReadBeforeWrite = flag("freshReadBeforeWrite"),
        freezeValues = flag("freezeValues"),
        strictUpdates = flag("strictUpdates"),
        maxBytes = amount("maxBytes"),
        budgetReserve = amount("budgetReserve"),
        renewSeconds = amount("renewSeconds"),
        refuseBuffers = flag("refuseBuffers"),
        debug = flag("debug"),
        writes = writes,
        rollout = rollout,
        doubleRun = flag("doubleRun"),
        replayCheck = flag("replayCheck"),
        detectYields = flag("detectYields"),
        validateEveryWrite = flag("validateEveryWrite"),
        viewSeconds = amount("viewSeconds"),
        viewEntries = amount("viewEntries"),
        viewReadsPerMinute = amount("viewReadsPerMinute"),
        storage = storage,
        unknownSlices = unknownSlices,
        unknownFields = unknownFields,
    }
end

return resolveOptions
