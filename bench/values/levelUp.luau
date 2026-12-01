-- The typical edit of the value measures: the level of one item goes up, the way a game writes an
-- immutable update. The root, the item list and the item are new tables; everything else is
-- shared with the old value.
local asTable = require("../../src/libraries/asTable")

local function levelUp(old: { [unknown]: unknown }, at: number): { [unknown]: unknown }
    local new = table.clone(old)
    local items = asTable(old.items)
    if items ~= nil and #items > 0 then
        local list = table.clone(items)
        local index = at % #list + 1
        local item: { [unknown]: unknown } = table.clone(asTable(list[index]) or {})
        item.level = (tonumber(item.level) or 0) + 1
        list[index] = item
        new.items = list
    end
    new.xp = (tonumber(old.xp) or 0) + 1
    return new
end

return levelUp
