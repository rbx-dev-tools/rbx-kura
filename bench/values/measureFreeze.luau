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
local levelUp = require("./levelUp")
local timePerCall = require("./timePerCall")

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
