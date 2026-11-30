-- What an observer that compares by identity sees: how many items of the new inventory are not
-- the old one's table at the same slot. One reference comparison per slot, no deep comparison.
local ImmutTypes = require("../ImmutTypes")

local function countChanged(old: ImmutTypes.Inventory, new: ImmutTypes.Inventory): number
    local changed = 0
    for index, item in new.items do
        if old.items[index] ~= item then
            changed += 1
        end
    end
    return changed
end

return countChanged
