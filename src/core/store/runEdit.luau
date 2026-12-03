-- The part of an update that runs game code (requirement A12): the edit, in the slice's writing
-- mode and with the double run when it is on (`runWrite`), the slice's validator and serializer
-- through `checkSlice`, and its valuables. `update` calls it through `callGame`, so a
-- raise or a yield in any of them refuses the update with nothing changed, and decides itself
-- what to keep. An edit that returns the value it was given changes nothing (design 20.5).
local OperationTypes = require("../operations/OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local checkSlice = require("../slices/checkSlice")
local deepFreeze = require("../../libraries/deepFreeze")
local explainDroppedField = require("./explainDroppedField")
local findLowered = require("../slices/findLowered")
local runWrite = require("../operations/runWrite")

local function runEdit(
    entry: SliceTypes.Entry,
    old: unknown,
    edit: StoreTypes.Edit,
    settings: OperationTypes.WriteSettings
): StoreTypes.Edited
    local written = runWrite(settings, function(data: unknown, _: unknown): (unknown, unknown)
        return edit(data), nil
    end, old, nil)
    local new = written.new
    local edited: StoreTypes.Edited =
        { written = written, changed = new ~= nil and new ~= old, refusal = nil, detail = nil, lowered = nil }
    if not edited.changed then
        return edited
    end
    if entry.freezeValues then
        deepFreeze(new)
    end
    edited.refusal, edited.detail = checkSlice(entry, new)
    if edited.refusal == "Invalid" then
        local who = `an update of slice "{entry.key}"`
        edited.detail = explainDroppedField(who, entry, old, new) or edited.detail
    end
    if edited.refusal == nil then
        edited.lowered = findLowered(entry, old, new)
    end
    return edited
end

return runEdit
