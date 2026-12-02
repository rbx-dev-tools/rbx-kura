-- An operation handle that carries only a name, for a spec that steps an operation by its name
-- alone: one another build declares, or one a step must name without the game's handle. What a
-- step keeps of an operation is its name; the samples only carry the types of a real handle.
local PlayerDataTypes = require("../../src/PlayerDataTypes")

local function operationNamed(name: string, slice: string): PlayerDataTypes.Operation<unknown, unknown, unknown>
    return {
        name = name,
        slice = slice,
        sample = function(_: unknown): unknown
            return nil
        end,
        dataSample = function(): unknown
            return nil
        end,
    }
end

return operationNamed
