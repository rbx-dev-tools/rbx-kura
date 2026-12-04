-- A future state as the zone `tx` stores it: the same fields, with the bytes in the arguments of
-- its steps as buffers (`encodeArgs`), which `readPrepared` turns back into strings. Pure.
local TransactionTypes = require("./TransactionTypes")
local encodeArgs = require("./encodeArgs")

local function storedPrepared(prepared: TransactionTypes.Prepared): unknown
    local steps: { { operation: string, args: unknown } } = {}
    for _, step in prepared.steps do
        table.insert(steps, { operation = step.operation, args = encodeArgs(step.args) })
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
