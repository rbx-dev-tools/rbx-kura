-- The live values of a session as a data store keeps them: each declared slice through its serializer,
-- when it has one. Values are immutable, so a slice with no serializer is stored as it is and the
-- snapshot of a save costs nothing.
--
-- A slice whose live value is the very table the last confirmed write encoded reuses the stored
-- form of that write (requirement E10, design 23.2): its serializer does not run again, so a renewal
-- with nothing changed does no work on the data. Identity is enough only because a value is never
-- changed in place, which the freeze of values enforces: a slice that does not freeze what it
-- hands out (a live game turned it off, A10) has its table encoded at every save, as a change made
-- in place would otherwise never reach the key. A value that is not a table cannot change in place.
--
-- The stored form is validated before it is sent (I6, design 22): a form the service would refuse
-- raises here, with the slice and the path, and the save fails without sending anything, instead
-- of raising inside the call while the other side of a transfer saves. A form that is reused was
-- validated when it was made, and is not walked again: a slice with no serializer keeps its value as
-- its own form for that.
--
-- With `held` (a session's save), each slice is written in the pair of versions `writePair` chooses
-- (design 30.5): with `rollout = "twoStep"`, an older pair while its switch says so, through the
-- `down` of the steps above it and its serializer entry (`encodePair`). A form is reused only in the
-- same pair, so a switch that turns on makes the next save encode the slice again. An older pair
-- that cannot be written (a `down` that fails) is written in the newest pair instead, and named in
-- the third answer, for the caller to report: never a lost save. Without `held` (an export), the
-- newest pair.
--
-- Returns the stored slices by key, the form of each one (with its pair), for the session to keep
-- once the write is confirmed, and what could not be written in its older pair.
local SliceTypes = require("./SliceTypes")
local encodePair = require("./encodePair")
local validateSerialized = require("./validateSerialized")
local writePair = require("./writePair")

local function encodeSlices(
    registry: SliceTypes.Registry,
    data: { [string]: unknown },
    known: { [string]: SliceTypes.StoredForm },
    held: { [string]: SliceTypes.Pair }?
): ({ [string]: unknown }, { [string]: SliceTypes.StoredForm }, { string })
    local stored: { [string]: unknown } = {}
    local forms: { [string]: SliceTypes.StoredForm } = {}
    local failures: { string } = {}
    local detect = registry.detectYields ~= false
    for _, key in registry.order do
        local value = data[key]
        local entry = registry.slices[key]
        local form = known[key]
        if value == nil then
            stored[key] = nil
            continue
        end
        local newest: SliceTypes.Pair = { serializer = #entry.serializers, version = #entry.migrations }
        local pair = newest
        if held ~= nil then
            pair = writePair(registry, entry, if form ~= nil then form.pair else held[key])
        end
        local older = pair.serializer ~= newest.serializer or pair.version ~= newest.version
        if
            form ~= nil
            and rawequal(form.live, value)
            and (entry.freezeValues or type(value) ~= "table")
            and form.pair.serializer == pair.serializer
            and form.pair.version == pair.version
        then
            stored[key] = form.stored
            forms[key] = form
            continue
        end
        local encodedOlder: unknown, failed: string? = nil, nil
        if older then
            encodedOlder, failed = encodePair(entry, value, pair, detect)
            if failed ~= nil then
                table.insert(failures, failed)
                pair = newest
            else
                stored[key] = encodedOlder
                forms[key] = { live = value, stored = encodedOlder, pair = pair }
            end
        end
        if not older or failed ~= nil then
            local encode = entry.serialize
            local encoded = if encode ~= nil then encode(value) else value
            local problem = validateSerialized(encoded)
            if problem ~= nil then
                error(`slice "{key}" has a stored form a data store refuses: {problem}`, 0)
            end
            stored[key] = encoded
            forms[key] = { live = value, stored = encoded, pair = pair }
        end
    end
    return stored, forms, failures
end

return encodeSlices
