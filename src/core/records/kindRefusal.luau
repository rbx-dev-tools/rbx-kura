-- Why a slice cannot be read or changed on the record of a session (N7): "WrongKind" when the
-- slice belongs to another kind of record. Nil when the record holds it.
local KuraTypes = require("../../KuraTypes")
local NamingTypes = require("../naming/NamingTypes")
local SessionTypes = require("../session/SessionTypes")
local holdsSlice = require("../slices/holdsSlice")
local kindOf = require("../naming/kindOf")

local function kindRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    slice: string
): KuraTypes.Reason?
    local entry = context.slices.slices[slice]
    local kind: NamingTypes.RecordKind? = kindOf(session.id)
    if entry ~= nil and kind ~= nil and not holdsSlice(entry.kind, kind) then
        return "WrongKind"
    end
    return nil
end

return kindRefusal
