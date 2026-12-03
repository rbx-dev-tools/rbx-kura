-- Narrows the stored value of a decision key to a Decision, or nil for an absent key or a value
-- that is not one.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local asTable = Kura.internal.asTable

local function readDecision(value: unknown): TransactionTypes.Decision?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local stored = fields.state
    local state: TransactionTypes.DecisionState? = if stored == "committed"
        then "committed"
        elseif stored == "aborted" then "aborted"
        else nil
    local listed = asTable(fields.participants)
    if state == nil or listed == nil then
        return nil
    end
    local participants: { string } = {}
    for _, record in listed do
        if type(record) ~= "string" then
            return nil
        end
        table.insert(participants, record)
    end
    local acknowledged: { [string]: boolean } = {}
    local marked: { [unknown]: unknown } = asTable(fields.acknowledged) or {}
    for record, done in marked do
        if type(record) == "string" and done == true then
            acknowledged[record] = true
        end
    end
    local by, at = fields.by, fields.at
    return {
        state = state,
        participants = participants,
        acknowledged = acknowledged,
        by = if type(by) == "string" then by else "",
        at = if type(at) == "number" then at else 0,
    }
end

return readDecision
