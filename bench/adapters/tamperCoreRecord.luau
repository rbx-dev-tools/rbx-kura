-- Changes the player data of a stored value of the core, as a tool or another build would: `change`
-- is given the game's slice. A field it adds that the test game does not declare becomes a slice of
-- its own beside the game's, which is how another place of the universe would have written it. A
-- field the slice already held stays in it, declared by the template or not (the items on the
-- ground of a player, which the template leaves out).
local asTable = require("../../src/libraries/asTable")
local coreSliceOf = require("./coreSliceOf")
local createTemplate = require("../game/createTemplate")

local function tamperCoreRecord(value: unknown, change: (data: { [unknown]: unknown }) -> ()): unknown
    local record = asTable(value)
    local slices = if record then asTable(record.data) else nil
    local slice = if slices then asTable((coreSliceOf(slices))) else nil
    if slices == nil or slice == nil then
        return value
    end
    local held = table.clone(slice)
    change(slice)
    local declared: { [unknown]: unknown } = asTable(createTemplate()) or {}
    for name, field in table.clone(slice) do
        if declared[name] == nil and held[name] == nil then
            slice[name] = nil
            slices[name] = field
        end
    end
    return value
end

return tamperCoreRecord
