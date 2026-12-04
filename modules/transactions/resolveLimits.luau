-- The limits of a transactions module, from what the game gave and the defaults (design 11.4):
-- each one checked against its range (`TransactionFormat.LIMIT_RANGES`) when the module is made,
-- as the core checks its options. A value out of range, or not a number, raises with what it
-- takes: a setting is never silently replaced by its default.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")

local function resolveLimits(config: TransactionTypes.Config): TransactionTypes.Limits
    local function limit(name: string, given: unknown, default: number): number
        if given == nil then
            return default
        end
        local range = TransactionFormat.LIMIT_RANGES[name]
        local low, high, whole = range.low, range.high, range.whole
        if type(given) == "number" and given >= low and given <= high and (not whole or math.floor(given) == given) then
            return given
        end
        local kind = if whole then "a whole number" else "a number"
        error(`transactions: the option "{name}" takes {kind} from {low} to {high}, not {tostring(given)}`, 0)
    end
    return {
        abortSeconds = limit("abortSeconds", config.abortSeconds, TransactionFormat.ABORT_SECONDS),
        outcomesKept = limit("outcomesKept", config.outcomesKept, TransactionFormat.OUTCOMES_KEPT),
        maxParticipants = limit("maxParticipants", config.maxParticipants, TransactionFormat.MAX_PARTICIPANTS),
    }
end

return resolveLimits
