-- What a confirmed save tells of the size of its record (requirement E7): the size is kept for the
-- session, a record over `RECORD_WARN_BYTES` is reported once per session, and so is, once per
-- instance, an average over it across the records this server holds. Storage is limited to
-- 500 MB plus 1 MB for each player who ever played, and billed past it (requirements, section 0):
-- an average over a megabyte is the alert that comes before the bill.
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")

local function watchRecordSize(context: SessionTypes.Context, session: SessionTypes.Session, bytes: number)
    local report = context.services.report
    session.recordBytes = bytes
    if bytes > SliceFormat.RECORD_WARN_BYTES and not session.sizeWarned then
        session.sizeWarned = true
        report.count("record.large", 1)
        report.warn(`the record {session.name.key} takes {bytes} bytes, over {SliceFormat.RECORD_WARN_BYTES}`)
    end
    if context.averageWarned then
        return
    end
    local total, count = 0, 0
    for _, held in context.acquired do
        local size = held.recordBytes
        if size ~= nil then
            total += size
            count += 1
        end
    end
    if count > 0 and total / count > SliceFormat.RECORD_WARN_BYTES then
        context.averageWarned = true
        report.count("record.averageLarge", 1)
        report.warn(
            `the {count} records this server holds take {math.floor(total / count)} bytes on average, over `
                .. `{SliceFormat.RECORD_WARN_BYTES}: storage past 1 MB a player is billed`
        )
    end
end

return watchRecordSize
