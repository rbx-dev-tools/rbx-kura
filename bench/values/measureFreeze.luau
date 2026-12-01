-- What deepFreeze costs on each profile, in microseconds: once on the whole value (a load), and on
-- one typical edit (an update), set beside what the core already spends on that edit and the edit
-- itself. The edit raises the level of one item, the way a game writes an immutable update: the
-- root, the item list and the item are new tables, everything else is shared with the old value,
-- which is frozen already, so deepFreeze stops there.
local SliceTypes = require("../../src/core/slices/SliceTypes")
local ValuesTypes = require("./ValuesTypes")
local asTable = require("../../src/libraries/asTable")
local checkSlice = require("../../src/core/slices/checkSlice")
local countTables = require("./countTables")
local declareSlice = require("../../src/core/slices/declareSlice")
local deepCopy = require("../../src/libraries/deepCopy")
local deepFreeze = require("../../src/libraries/deepFreeze")
local timePerCall = require("./timePerCall")

-- The edit: a new root, a new item list and a new item, the rest shared.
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

local function measureFreeze(profiles: { ValuesTypes.Profile }, rounds: number): { ValuesTypes.FreezeRow }
    local rows: { ValuesTypes.FreezeRow } = {}
    for _, profile in profiles do
        local base = asTable(deepCopy(profile.value)) or {}
        local entry: SliceTypes.Entry = declareSlice({ slices = {}, order = {} }, { key = "profile", default = {} })
        local load = timePerCall(rounds, function()
            return deepCopy(base)
        end, deepFreeze)
        deepFreeze(base)
        local at = 0
        local function nextEdit(): { [unknown]: unknown }
            at += 1
            return levelUp(base, at)
        end
        table.insert(rows, {
            name = profile.name,
            tables = countTables(base),
            load = load,
            update = timePerCall(rounds * 20, nextEdit, deepFreeze),
            check = timePerCall(rounds * 5, nextEdit, function(new)
                checkSlice(entry, new)
            end),
            edit = timePerCall(rounds * 20, function()
                at += 1
                return at
            end, function(index)
                levelUp(base, index)
            end),
        })
    end
    return rows
end

return measureFreeze
