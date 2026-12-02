-- Narrows a stored value of unknown shape to a Delivery, or nil. Nothing here assumes the entry
-- was written by this build: an inbox is a zone other servers and tools write.
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.plugin.asTable

local function isCount(value: unknown): boolean
    return type(value) == "number" and value % 1 == 0 and value >= 1
end

local function readDelivery(value: unknown): InboxTypes.Delivery?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local from, to, seq, operation = fields.from, fields.to, fields.seq, fields.operation
    if type(from) ~= "string" or type(to) ~= "string" or type(operation) ~= "string" then
        return nil
    end
    if type(seq) ~= "number" or not isCount(seq) then
        return nil
    end
    local after = fields.after
    if after ~= nil and (type(after) ~= "number" or after % 1 ~= 0 or after < 0 or after >= seq) then
        return nil
    end
    local amounts: { [string]: number } = {}
    local storedAmounts: { [unknown]: unknown } = asTable(fields.amounts) or {}
    for total, amount in storedAmounts do
        if type(total) ~= "string" or type(amount) ~= "number" then
            return nil
        end
        amounts[total] = amount
    end
    local uniques: { string }? = nil
    local storedUniques = asTable(fields.uniques)
    if storedUniques ~= nil then
        local ids: { string } = {}
        for _, id in storedUniques do
            if type(id) ~= "string" then
                return nil
            end
            table.insert(ids, id)
        end
        table.sort(ids)
        uniques = if #ids > 0 then ids else nil
    end
    return {
        from = from,
        to = to,
        seq = seq,
        after = if type(after) == "number" then after else nil,
        operation = operation,
        args = fields.args,
        amounts = amounts,
        uniques = uniques,
    }
end

return readDelivery
