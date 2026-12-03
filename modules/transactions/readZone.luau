-- Narrows the zone `tx` of a record, or of the memory of a session, to its typed shape. A value
-- that is absent or not a zone reads as an empty one; an outcome that is not one is skipped. The
-- two fields that only memory has (`prepare`, `resolve`) are read when they are there.
--
-- A pending state that is there and cannot be read as one (another build wrote it) is never read
-- as "none": it is handed back as it is, in `foreign`, for the write that carries it through and
-- for the load that refuses to serve the record.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local readPrepared = require("./readPrepared")
local asTable = Kura.internal.asTable

local function readOutcome(value: unknown): TransactionTypes.Outcome?
    if value == "applied" then
        return "applied"
    elseif value == "aborted" then
        return "aborted"
    end
    return nil
end

local function readZone(value: unknown): TransactionTypes.Memory
    local fields: { [unknown]: unknown } = asTable(value) or {}
    local resolved: { [string]: TransactionTypes.Recorded } = {}
    local highest = 0
    local stored: { [unknown]: unknown } = asTable(fields.resolved) or {}
    for id, one in stored do
        local recorded = asTable(one)
        local outcome: TransactionTypes.Outcome? = if recorded ~= nil then readOutcome(recorded.outcome) else nil
        local n = if recorded ~= nil then recorded.n else nil
        if type(id) == "string" and outcome ~= nil and type(n) == "number" then
            local entry: TransactionTypes.Recorded = { outcome = outcome, n = n }
            resolved[id] = entry
            highest = math.max(highest, n)
        end
    end
    local count = fields.count
    local asked = asTable(fields.resolve)
    local askedId = if asked ~= nil then asked.id else nil
    local askedOutcome: TransactionTypes.Outcome? = if asked ~= nil then readOutcome(asked.outcome) else nil
    local pending = readPrepared(fields.pending)
    local foreign: unknown = fields.foreign
    if pending == nil and fields.pending ~= nil then
        foreign = fields.pending
    end
    return {
        pending = pending,
        foreign = foreign,
        resolved = resolved,
        -- Never under an `n` already given, so a new outcome is always the most recent.
        count = math.max(if type(count) == "number" then count else 0, highest),
        prepare = readPrepared(fields.prepare),
        resolve = if type(askedId) == "string" and askedOutcome ~= nil
            then { id = askedId, outcome = askedOutcome }
            else nil,
    }
end

return readZone
