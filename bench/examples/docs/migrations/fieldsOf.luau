-- Migrations page: the helper a game writes once for its steps, which get the stored value as
-- `unknown`.

--- page
-- A step gets the stored value as `unknown`: this reads it as a table of fields.
local function fieldsOf(value: unknown): { [string]: unknown }
    if type(value) == "table" then
        -- The check above proved a table; Luau refines it to `table`, which it will not index.
        return value :: { [string]: unknown }
    end
    return {}
end
--- end

return fieldsOf
