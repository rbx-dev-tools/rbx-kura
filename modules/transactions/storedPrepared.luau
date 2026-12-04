-- A future state as the zone `tx` stores it: the same fields, with the strings that are not UTF-8
-- in the arguments of its steps as buffers (`storableBytes`), which `readPrepared` turns back into
-- strings (`decodeArgs`). Before, such a string made every prepare fail (`PrepareFailed`). Pure.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local storableBytes = Kura.internal.storableBytes

local function storedPrepared(prepared: TransactionTypes.Prepared): unknown
    local steps: { { operation: string, args: unknown } } = {}
    for _, step in prepared.steps do
        table.insert(steps, { operation = step.operation, args = storableBytes(step.args) })
    end
    return {
        id = prepared.id,
        participants = prepared.participants,
        steps = steps,
        slices = prepared.slices,
        by = prepared.by,
        at = prepared.at,
    }
end

return storedPrepared
