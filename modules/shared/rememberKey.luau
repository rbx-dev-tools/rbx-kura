-- Keeps what a shared key held for `read` (design 34.2), filled from the default and frozen, unless
-- this server already saw a newer version of it.
local Kura = require("./roblox_packages/Kura")
local SharedTypes = require("./SharedTypes")
local deepCopy = Kura.internal.deepCopy
local deepFreeze = Kura.internal.deepFreeze
local fillFromDefault = Kura.internal.fillFromDefault

local function rememberKey(state: SharedTypes.State, key: string, stored: SharedTypes.Stored): SharedTypes.Seen
    local before = state.seen[key]
    if before ~= nil and before.version > stored.version then
        return before
    end
    local data: unknown = nil
    if not stored.erased then
        data = if stored.data == nil
            then deepCopy(state.rules.default)
            else fillFromDefault(deepCopy(stored.data), state.rules.default, true)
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
