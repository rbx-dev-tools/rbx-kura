-- One record of an export (requirement X5, design 32.8): its slices in their stored form, the
-- form the data store keeps, at the versions of this build, with the index zone of the record (the
-- slots and member records a profile lists). A record this server holds is taken from memory,
-- with no request. Any other is read once, fresh, and decoded as a load decodes it
-- (`decodeView`): a record another server holds gives what that server last saved. Nothing is
-- written. Yields, unless the record is held here.
--
-- A read is refused with "Limited" before it is sent when the server's read budget is down to
-- what its loads need, as a view is (`viewRefusal`): an export never delays a load.
local NamingTypes = require("../naming/NamingTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsFormat = require("../records/RecordsFormat")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local ViewFormat = require("../view/ViewFormat")
local decodeView = require("../view/decodeView")
local deepCopy = require("../../libraries/deepCopy")
local encodeSlices = require("../slices/encodeSlices")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local nameRecord = require("../naming/nameRecord")
local readKey = require("./readKey")
local readRecord = require("../record/readRecord")

local function entry(
    id: PlayerDataTypes.Id,
    kind: NamingTypes.RecordKind,
    status: ToolTypes.ExportStatus,
    data: { [string]: unknown },
    reason: PlayerDataTypes.Reason?,
    detail: string?
): ToolTypes.ExportedRecord
    return { id = id, kind = kind, status = status, data = data, reason = reason, detail = detail }
end

-- The stored form of the slices, as a copy the caller may change or encode.
local function storedOf(context: SessionTypes.Context, data: { [string]: unknown }): { [string]: unknown }
    local stored = encodeSlices(context.slices, data, {})
    local copy: { [string]: unknown } = {}
    for key, value in stored do
        copy[key] = deepCopy(value)
    end
    return copy
end

local function exportRecord(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id,
    kind: NamingTypes.RecordKind
): (ToolTypes.ExportedRecord, unknown)
    local session = context.held[id]
    if session ~= nil then
        return entry(id, kind, "found", storedOf(context, session.data), nil, nil),
            session.zones[RecordsFormat.INDEX_ZONE]
    end
    local services = context.services
    local port = services.budget
    if port ~= nil and port.available("GetAsync") - 1 < ViewFormat.BUDGET_FLOOR then
        return entry(id, kind, "refused", {}, "Limited", "the read budget is kept for the loads"), nil
    end
    local isStudio = services.server.isStudio
    local name = nameRecord(context.naming, id, isStudio)
    services.report.count("export.read", 1)
    local value, problem = readKey(context, function(): unknown
        return (services.dataStores.getFresh(name.store, name.key))
    end)
    if problem ~= nil then
        return entry(id, kind, "refused", {}, "ReadFailed", problem), nil
    end
    local decoded = decodeView(context.slices, context.mode, value, isStudio, kind)
    if decoded.kind == "absent" then
        return entry(id, kind, "absent", {}, nil, nil), nil
    elseif decoded.kind == "refused" then
        return entry(id, kind, "refused", {}, decoded.reason, decoded.detail), nil
    elseif decoded.kind == "found" then
        -- Decoded already, so the value is a record of a known format.
        local record = readRecord(value)
        local index = if record ~= nil then record.zones[RecordsFormat.INDEX_ZONE] else nil
        return entry(id, kind, "found", storedOf(context, decoded.data), nil, nil), index
    end
    local unreachable = exhaustiveMatch(decoded.kind)
    return unreachable, nil
end

return exportRecord
