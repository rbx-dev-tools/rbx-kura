-- Reads the twelve components of a CFrame, position then rotation matrix by rows, as
-- `GetComponents` gives them. Raises when the value is not a CFrame or a component is not finite.
local CodecFormat = require("./CodecFormat")
local checkDatatype = require("./checkDatatype")
local isFiniteNumber = require("../../libraries/isFiniteNumber")

local function readComponents(value: unknown): { number }
    checkDatatype(value, "CFrame")
    local ok, components = pcall(function(): { unknown }
        -- The same cast as in `readField`, for a method: a CFrame is an opaque `V` to the library,
        -- analysed with no Roblox type, and every component is checked below.
        return { (value :: any):GetComponents() }
    end)
    if not ok or #components ~= CodecFormat.CFRAME_FULL then
        error("a CFrame whose components cannot be read", 0)
    end
    local numbers: { number } = {}
    for _, component in components do
        if type(component) ~= "number" or not isFiniteNumber(component) then
            error("a CFrame with a component that is not a finite number", 0)
        end
        table.insert(numbers, component)
    end
    return numbers
end

return readComponents
