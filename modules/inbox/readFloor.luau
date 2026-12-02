-- The number a floor zone holds (`sentFloor`, `appliedFloor`, design 11.3), 0 when absent or not
-- a number.
local function readFloor(zone: unknown): number
    return if type(zone) == "number" and zone >= 0 then zone else 0
end

return readFloor
