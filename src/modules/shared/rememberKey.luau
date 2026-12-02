-- Keeps what a shared key held for `read` (design 34.2), filled from the default and frozen, unless
-- this server already saw a newer version of it.
local SharedTypes = require("./SharedTypes")
local deepCopy = require("../../libraries/deepCopy")
local deepFreeze = require("../../libraries/deepFreeze")
local fillFromDefault = require("../../core/slices/fillFromDefault")

local function rememberKey(state: SharedTypes.State, key: string, stored: SharedTypes.Stored): SharedTypes.Seen
    local before = state.seen[key]
    if before ~= nil and before.version > stored.version then
        return before
    end
    local data: unknown = nil
    if not stored.erased then
        data = if stored.data == nil
            then deepCopy(state.rules.default)
            else fillFromDefault(deepCopy(stored.data), state.rules.default)
        deepFreeze(data)
    end
    local seen: SharedTypes.Seen = {
        data = data,
        version = stored.version,
        at = state.host.services.clocks.clock(),
        erased = stored.erased == true,
    }
    state.seen[key] = seen
    return seen
end

return rememberKey
