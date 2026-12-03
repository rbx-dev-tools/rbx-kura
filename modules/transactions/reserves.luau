-- Whether a hold reserves a slice of its record now: nothing but the steps of its transaction may
-- change the slice (design 11.4). Never yields. `slice` nil asks for any slice of the record.
--
-- A reservation is there so that the steps a prepare accepted are still accepted when they are
-- applied. It lasts from step 0 until nothing is left to apply:
--   - the steps are in memory ("asked"): they cannot be refused any more, and what the game or a
--     collector changes from here is a change on top of them, carried by the same write;
--   - the transaction is known to be aborted: its steps will never be applied, by this session or
--     by any other.
-- It must not last longer. The save that releases a record is the last call of the `beforeSave`
-- collectors, and a slice still reserved then loses what they held.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function reserves(hold: TransactionTypes.Hold?, slice: string?): boolean
    if hold == nil or hold.decision == "aborted" then
        return false
    end
    local phase: TransactionTypes.Phase = hold.phase
    if phase == "asked" or phase == "resolved" then
        return false
    elseif phase == "reserved" or phase == "prepared" or phase == "decided" or phase == "applying" then
        return slice == nil or table.find(hold.prepared.slices, slice) ~= nil
    end
    return exhaustiveMatch(phase)
end

return reserves
