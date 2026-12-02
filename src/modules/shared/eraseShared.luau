-- `eraseAsync` (design 34.8): empties a shared key for good, in one write. The key keeps the
-- format, a version one higher and the mark, and nothing else: no value, no log. Every later
-- write is refused with `Erased` by the transform, and a read answers `Erased`. Yields. A key that
-- is not a shared record is left as it is (`Corrupt`); a call that raised answers `ReadFailed`.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local readSharedKey = require("./readSharedKey")
local rememberKey = require("./rememberKey")
local safeCall = require("../../libraries/safeCall")

local function eraseShared(state: SharedTypes.State, sharedId: string): PlayerDataTypes.Result<nil>
    local services = state.host.services
    local key = state.keyOf(sharedId)
    local corrupt = false
    local written: SharedTypes.Stored? = nil
    local store = services.dataStores.get(state.store)
    local failure = safeCall(function()
        store:UpdateAsync(key, function(value: unknown): (unknown, { number }?, { [string]: unknown }?)
            local stored, problem = readSharedKey(value)
            corrupt, written = problem ~= nil, nil
            if problem ~= nil then
                return nil, nil, nil
            end
            local version = if stored ~= nil then stored.version + 1 else 1
            local erased: SharedTypes.Stored = {
                shared = SharedFormat.FORMAT,
                version = version,
                data = nil,
                writers = {},
                floor = version,
                erased = true,
            }
            written = erased
            return erased, nil, nil
        end)
    end)
    if failure ~= nil then
        return { ok = false, reason = "ReadFailed", detail = failure.message }
    elseif corrupt then
        return { ok = false, reason = "Corrupt", detail = "the key does not hold a shared record" }
    end
    if written ~= nil then
        rememberKey(state, sharedId, written)
    end
    return { ok = true, value = nil }
end

return eraseShared
