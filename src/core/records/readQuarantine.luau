-- Reads the quarantine copy of a record (I4, design 32.4) for an admin: what a load refused as
-- `Corrupt` copied before it answered. Yields. A fresh read, never the cache: the copy an admin
-- inspects is the one the service holds. Nil when there is no copy, `ReadFailed` when the read
-- raised or gave no answer in time. A value that is not a copy (written by hand) is answered with
-- its fields as far as they have their type, and `raw` as it is.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local asTable = require("../../libraries/asTable")
local callWithin = require("../../libraries/callWithin")
local nameQuarantine = require("../naming/nameQuarantine")

local function readQuarantine(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id
): PlayerDataTypes.Result<PlayerDataTypes.QuarantineCopy?>
    local services = context.services
    local name = nameQuarantine(context.naming, id, services.server.isStudio)
    local answer = callWithin(
        services.tasks.spawn,
        services.tasks.delay,
        services.tasks.resume,
        SessionFormat.CALL_TIMEOUT_SECONDS,
        function(): unknown
            return (services.dataStores.getFresh(name.store, name.key))
        end
    )
    local value: unknown = nil
    if answer.status == "returned" then
        value = answer.value
    else
        return { ok = false, reason = "ReadFailed" }
    end
    local fields = asTable(value)
    if fields == nil then
        return { ok = true, value = nil }
    end
    local store, key, detail, version = fields.store, fields.key, fields.detail, fields.version
    local updatedTime, at, server = fields.updatedTime, fields.at, fields.server
    local copy: PlayerDataTypes.QuarantineCopy = {
        store = if type(store) == "string" then store else "",
        key = if type(key) == "string" then key else "",
        raw = fields.raw,
        detail = if type(detail) == "string" then detail else "",
        version = if type(version) == "string" then version else nil,
        updatedTime = if type(updatedTime) == "number" then updatedTime else nil,
        at = if type(at) == "number" then at else 0,
        server = if type(server) == "string" then server else "",
    }
    return { ok = true, value = copy }
end

return readQuarantine
