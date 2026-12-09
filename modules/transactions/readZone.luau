-- Narrows the zone `tx` of a record, or of the memory of a session, to its typed shape. A value
-- that is absent or not a zone reads as an empty one. The two fields that only memory has
-- (`prepare`, `resolve`) are read when they are there.
--
-- An outcome is stored as a whole number (design 38.3): `n` for an applied trade, `-n` for an
-- aborted one. Any other value is skipped, the table `{ n, outcome }` of a 1.x build included
-- (design 38.4): the record forgets that outcome. The count is the highest `n` kept, since the
-- most recent outcome is always kept; a stored `count` is not read.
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
    for id, signed in stored do
        if type(id) == "string" and type(signed) == "number" and signed ~= 0 and signed % 1 == 0 then
            local n = math.abs(signed)
            local outcome: TransactionTypes.Outcome = "aborted"
            if signed > 0 then
                outcome = "applied"
            end
            local entry: TransactionTypes.Recorded = { outcome = outcome, n = n }
            resolved[id] = entry
            highest = math.max(highest, n)
        end
    end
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
        count = highest,
        prepare = readPrepared(fields.prepare),
        resolve = if type(askedId) == "string" and askedOutcome ~= nil
            then { id = askedId, outcome = askedOutcome }
            else nil,
    }
end

return readZone
