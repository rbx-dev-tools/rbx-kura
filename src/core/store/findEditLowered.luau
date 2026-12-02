-- What the update steps of one `applyAll` lower, measured on the whole change (requirements A3,
-- A19): the sum of their differences per amount, and the unique items they drop that no step of the
-- change brings back in. An item an update takes out of one slice and another step puts in
-- another has not left the record. Answers the slice of the last update step that lowered it, and
-- what it lowers in words, or nil when the updates let nothing out.
local StoreTypes = require("./StoreTypes")

local function findEditLowered(flows: { StoreTypes.EditFlow }, arrived: { [string]: boolean }): (string?, string?)
    local net: { [string]: number } = {}
    local by: { [string]: string } = {}
    for _, flow in flows do
        for name, difference in flow.deltas do
            net[name] = (net[name] or 0) + difference
            if difference < 0 then
                by[name] = flow.slice
            end
        end
    end
    for _, flow in flows do
        for name, ids in flow.uniquesOut do
            for _, unique in ids do
                if not arrived[unique] then
                    return flow.slice, `the unique item "{unique}" of "{name}"`
                end
            end
        end
    end
    -- In the order of the names, so the same change is always reported the same way.
    local lowered: { string } = {}
    for name, difference in net do
        if difference < 0 then
            table.insert(lowered, name)
        end
    end
    table.sort(lowered)
    local name = lowered[1]
    if name == nil then
        return nil, nil
    end
    return by[name], `the valuable "{name}"`
end

return findEditLowered
