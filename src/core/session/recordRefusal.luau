-- Whether a new value of a slice would make the whole record too large (requirement E7): each
-- slice has its own limit, and seventeen slices at theirs pass what a key holds. The sizes of the
-- declared slices are summed, each as `checkSlice` or a load measured it, with what the JSON of
-- an object adds for each key; over `RECORD_MAX_BYTES` the write is refused with `TooLarge`,
-- unless it makes its slice smaller: a record already too large must be let shrink. The limit
-- stays under the 4 MiB of a key by what the zones of the plug-ins and the slices of other builds
-- may take, which an edit does not see; the save measures those, exactly (`recordBytes`).
--
-- `working` holds the values earlier steps of the same change gave other slices. A serializer that
-- raises or yields here counts for nothing: the save reports it.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")
local SliceTypes = require("../slices/SliceTypes")
local callGame = require("../../libraries/callGame")
local sliceBytes = require("../slices/sliceBytes")

-- The size of one value. Only a serializer is game code: a size already known, or one of a slice with
-- no serializer, costs no coroutine. A value that is not a table is kept by value with the session
-- (`scalarSizes`), so a large string slice is not encoded again at each edit of another slice.
local function measure(
    detectYields: boolean,
    session: SessionTypes.Session,
    key: string,
    entry: SliceTypes.Entry,
    value: unknown
): number?
    if value == nil then
        return 0
    end
    local known = entry.sizes[value]
    local last = session.scalarSizes[key]
    if known ~= nil then
        return known
    elseif last ~= nil and last.value == value then
        return last.bytes
    end
    local bytes: number? = nil
    if entry.serialize == nil then
        bytes = sliceBytes(entry, value)
    else
        local failure, measured = callGame(detectYields, sliceBytes, entry, value)
        bytes = if failure == nil then measured else nil
    end
    if bytes ~= nil and type(value) ~= "table" then
        session.scalarSizes[key] = { value = value, bytes = bytes }
    end
    return bytes
end

local function recordRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    working: { [string]: unknown }?
): (KuraTypes.Reason?, string?)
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
        local bytes = measure(context.detectYields, session, other, entry, value) or 0
        if other == key then
            local before = measure(context.detectYields, session, other, entry, held)
            grew = before == nil or bytes > before
        end
        if value ~= nil then
            total += bytes + #other + SliceFormat.FIELD_BYTES
        end
    end
    local limit = SliceFormat.RECORD_MAX_BYTES
    if grew and total > limit then
        return "TooLarge", `the record would take {total} bytes with this value of slice "{key}", over its {limit}`
    end
    return nil, nil
end

return recordRefusal
