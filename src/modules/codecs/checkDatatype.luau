-- Raises unless a value is of the named Roblox datatype, as `typeof` names it, for an encoder. The
-- name is a parameter: a literal `typeof(value) == "CFrame"` makes the analyser look for a type
-- named CFrame, which does not exist where the library is analysed (no Roblox types).
local function checkDatatype(value: unknown, datatype: string)
    if typeof(value) ~= datatype then
        error(`expected a {datatype}, got a {typeof(value)}`, 0)
    end
end

return checkDatatype
