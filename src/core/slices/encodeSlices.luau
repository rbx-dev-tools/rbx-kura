-- The live values of a session as a data store keeps them: each declared slice through its codec,
-- when it has one. Values are immutable, so a slice with no codec is stored as it is and the
-- snapshot of a save costs nothing.
--
-- A slice whose live value is the very table the last confirmed write encoded reuses the stored
-- form of that write (requirement E10, design 23.2): its codec does not run again, so a renewal
-- with nothing changed does no work on the data. Identity is enough only because a value is never
-- changed in place, which the freeze of values enforces: a slice that does not freeze what it
-- hands out (a live game turned it off, A10) has its table encoded at every save, as a change made
-- in place would otherwise never reach the key. A value that is not a table cannot change in place.
--
-- Returns the stored slices by key, and the form of each one, for the session to keep once the
-- write is confirmed.
local SliceTypes = require("./SliceTypes")

local function encodeSlices(
    registry: SliceTypes.Registry,
    data: { [string]: unknown },
    known: { [string]: SliceTypes.StoredForm }
): ({ [string]: unknown }, { [string]: SliceTypes.StoredForm })
    local stored: { [string]: unknown } = {}
    local forms: { [string]: SliceTypes.StoredForm } = {}
    for _, key in registry.order do
        local value = data[key]
        local entry = registry.slices[key]
        local encode = entry.encode
        local form = known[key]
        if value == nil or encode == nil then
            stored[key] = value
        elseif form ~= nil and rawequal(form.live, value) and (entry.freezeValues or type(value) ~= "table") then
            stored[key] = form.stored
            forms[key] = form
        else
            local encoded = encode(value)
            stored[key] = encoded
            forms[key] = { live = value, stored = encoded }
        end
    end
    return stored, forms
end

return encodeSlices
