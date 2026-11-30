-- Whether a number is one a data store keeps as it is: not NaN and not infinite.
local function isFiniteNumber(value: number): boolean
    return value == value and value ~= math.huge and value ~= -math.huge
end

return isFiniteNumber
