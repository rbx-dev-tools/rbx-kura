-- The versions a record's key keeps (requirement X2, design 32.8): `ListVersionsAsync`, every
-- page, oldest first, between two times in milliseconds (nil: no bound), each page tried again
-- after a pause while it raises (`readPages`). Read only. Yields.
--
-- "ReadFailed" when the storage keeps no versions (the memory stores of Studio) or a page could
-- not be had after its tries: a list with a hole would let an admin pick a time it does not show.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local nameRecord = require("../naming/nameRecord")
local readPages = require("../../libraries/readPages")
local subjectOf = require("../naming/subjectOf")

local function bound(value: number?, what: string): number
    if value == nil then
        return 0
    elseif type(value) ~= "number" or value ~= value or value < 0 then
        error(`listVersionsAsync: {what} is a time in milliseconds since the Unix epoch, got {tostring(value)}`, 0)
    end
    return value
end

local function listVersions(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id,
    fromMs: number?,
    toMs: number?
): PlayerDataTypes.Result<{ ToolTypes.RecordVersion }>
    if subjectOf(id) == nil then
        error(`listVersionsAsync: {tostring(id)} is not the id of a record`, 0)
    end
    local minMs, maxMs = bound(fromMs, "fromMs"), bound(toMs, "toMs")
    if context.closing then
        return { ok = false, reason = "Closing" }
    end
    local services = context.services
    local list = services.dataStores.listVersions
    if list == nil then
        return { ok = false, reason = "ReadFailed", detail = "this storage keeps no versions" }
    end
    local name = nameRecord(context.naming, id, services.server.isStudio)
    local read = readPages<<ServiceTypes.VersionInfo>>(function()
        return list(name.store, name.key, minMs, maxMs)
    end, services.tasks.wait, services.random.next)
    if not read.complete then
        local detail: unknown = if read.failure ~= nil then read.failure.message else nil
        return { ok = false, reason = "ReadFailed", detail = detail }
    end
    local versions: { ToolTypes.RecordVersion } = {}
    for _, info in read.items do
        table.insert(versions, { version = info.Version, createdMs = info.CreatedTime, deleted = info.IsDeleted })
    end
    return { ok = true, value = versions }
end

return listVersions
