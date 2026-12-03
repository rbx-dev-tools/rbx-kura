-- Narrows a stored entry of unknown shape to a Delivery, or nil. Nothing here assumes the entry
-- was written by this build: an inbox is a zone other servers and tools write.
--
-- The stored form leaves out what its place says (`storedDelivery`): the key names the partner
-- and the number, and `self`, the record that holds the zone, is the other end: the source of an
-- outgoing entry (`outbox`), the target of an incoming one (`inbox`, `parked`).
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local splitKey = require("./splitKey")
local asTable = Kura.internal.asTable

local function readDelivery(value: unknown, key: unknown, self: string, outgoing: boolean): InboxTypes.Delivery?
    local fields = asTable(value)
    local partner, seq = splitKey(key)
    if fields == nil or partner == nil or seq == nil then
        return nil
    end
    local operation = fields.operation
    if type(operation) ~= "string" then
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
        from = if outgoing then self else partner,
        to = if outgoing then partner else self,
        seq = seq,
        after = if type(after) == "number" then after else nil,
        operation = operation,
        args = fields.args,
        amounts = amounts,
        uniques = uniques,
    }
end

return readDelivery
