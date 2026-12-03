-- The detail of an `Invalid` refusal when the new value lacks a field the old one held: what was
-- dropped and what to write instead. Nil when no field of the default was dropped, and the
-- refusal keeps the detail of the check. `who` names the code: an operation or an update.
local SliceTypes = require("../slices/SliceTypes")
local findDroppedField = require("../slices/findDroppedField")

local function explainDroppedField(who: string, entry: SliceTypes.Entry, old: unknown, new: unknown): string?
    local field = findDroppedField(entry.default, old, new)
    if field == nil then
        return nil
    end
    return `{who} returned a table without {field}: change the table you received and return it, `
        .. "instead of building a new one"
end

return explainDroppedField
