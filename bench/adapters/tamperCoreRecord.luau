-- Changes the player data of a stored value of the core, as a tool or another build would: `change`
-- is given the game's slice. A field it adds that the test game does not declare becomes a slice of
-- its own beside the game's, which is how another place of the universe would have written it.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local asTable = require("../../src/libraries/asTable")
local createTemplate = require("../game/createTemplate")

local function tamperCoreRecord(value: unknown, change: (data: { [unknown]: unknown }) -> ()): unknown
    local record = asTable(value)
    local slices = if record then asTable(record.data) else nil
    local slice = if slices then asTable(slices[CoreAdapterFormat.SLICE_KEY]) else nil
    if slices == nil or slice == nil then
        return value
    end
    change(slice)
    local declared: { [unknown]: unknown } = asTable(createTemplate()) or {}
    for name, field in table.clone(slice) do
        if declared[name] == nil then
            slice[name] = nil
            slices[name] = field
        end
    end
    return value
end

return tamperCoreRecord
