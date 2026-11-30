-- Narrows a value of unknown shape (what a data store returned, what a library stored) to a table
-- that can be read and iterated, or nil when it is not a table.
local function asTable(value: unknown): { [unknown]: unknown }?
    if type(value) == "table" then
        -- The cast states what the check above just proved: Luau refines the value to `table`, a
        -- type it will neither index nor iterate.
        return value :: { [unknown]: unknown }
    end
    return nil
end

return asTable
