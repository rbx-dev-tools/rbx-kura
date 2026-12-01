-- Whether a new value of a slice would make the whole record too large (requirement E7): each
-- slice has its own limit, and seventeen slices at theirs pass what a key holds. The sizes of the
-- declared slices are summed, each as `checkSlice` or a load measured it, with what the JSON of
-- an object adds for each key; over `RECORD_MAX_BYTES` the write is refused with `TooLarge`,
-- unless it makes its slice smaller: a record already too large must be let shrink. The limit
-- stays under the 4 MiB of a key by what the zones of the plug-ins and the slices of other builds
-- may take, which an edit does not see; the save measures those, exactly (`recordBytes`).
--
-- `working` holds the values earlier steps of the same change gave other slices. A codec that
-- raises or yields here counts for nothing: the save reports it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")
local SliceTypes = require("../slices/SliceTypes")
local callGame = require("../../libraries/callGame")
local sliceBytes = require("../slices/sliceBytes")

-- What the JSON of an object adds around the value of a field: two quotes, a colon and a comma.
local FIELD_BYTES = 4

-- The size of one value. Only a codec is game code: a size already known, or one of a slice with
-- no codec, costs no coroutine.
local function measure(detectYields: boolean, entry: SliceTypes.Entry, value: unknown): number?
    if value == nil then
        return 0
    end
    local known = entry.sizes[value]
    if known ~= nil then
        return known
    elseif entry.encode == nil then
        return sliceBytes(entry, value)
    end
    local failure, bytes = callGame(detectYields, sliceBytes, entry, value)
    return if failure == nil then bytes else nil
end

local function recordRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    working: { [string]: unknown }?
): (PlayerDataTypes.Reason?, string?)
    local total, grew = 0, false
    for _, other in context.slices.order do
        if other ~= key and session.data[other] == nil and (working == nil or working[other] == nil) then
            -- A slice of another kind of record (N7): this record does not hold it.
            continue
        end
        local entry = context.slices.slices[other]
        local held = session.data[other]
        local value = if other == key
            then new
            elseif working ~= nil and working[other] ~= nil then working[other]
            else held
        local bytes = measure(context.detectYields, entry, value) or 0
        if other == key then
            local before = measure(context.detectYields, entry, held)
            grew = before == nil or bytes > before
        end
        if value ~= nil then
            total += bytes + #other + FIELD_BYTES
        end
    end
    if grew and total > SliceFormat.RECORD_MAX_BYTES then
        return "TooLarge",
            `the record would take {total} bytes with this value of slice "{key}", over its {SliceFormat.RECORD_MAX_BYTES}`
    end
    return nil, nil
end

return recordRefusal
