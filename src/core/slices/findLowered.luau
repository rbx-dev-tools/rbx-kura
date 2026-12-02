-- What a new value of a slice lets out against the old one, in words, or nil (requirement A3): an
-- amount among its valuables that went down, or a unique id one of them no longer holds. A plain
-- update (`runEdit`) and a value a `beforeSave` collector hands over (`collectSlices`) are measured
-- the same way. Runs the game's valuables: the caller runs it through the yield check (A12).
local SliceTypes = require("./SliceTypes")
local measureValuables = require("./measureValuables")

local function findLowered(entry: SliceTypes.Entry, old: unknown, new: unknown): string?
    if next(entry.valuables) == nil then
        return nil
    end
    local lowered: string? = nil
    local before, after = measureValuables(entry, old), measureValuables(entry, new)
    for name, amount in before.amounts do
        if (after.amounts[name] or 0) < amount then
            lowered = `the valuable "{name}"`
        end
    end
    for name, held in before.uniques do
        local kept = after.uniques[name] or {}
        for unique in held do
            if not kept[unique] then
                lowered = `the unique item "{unique}" of "{name}"`
            end
        end
    end
    return lowered
end

return findLowered
