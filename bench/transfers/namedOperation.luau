-- The handle of an operation known only by its name, which is all an order keeps of it: for the
-- specs that send an order a build may not know. The samples are types, never called.
local PlayerDataTypes = require("../../src/PlayerDataTypes")

local function namedOperation(name: string): PlayerDataTypes.Operation<unknown, nil>
    return {
        name = name,
        slice = "",
        sample = function(_: unknown): nil
            return nil
        end,
        dataSample = function(): nil
            return nil
        end,
    }
end

return namedOperation
