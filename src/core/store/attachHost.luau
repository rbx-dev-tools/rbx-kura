-- Gives a store its host (design 11.1), under a key no type names, so that a game never sees it.
-- The host lives on the store itself, not in a weak-keyed map beside it: Luau has no ephemeron
-- tables, so a map whose host leads back to its store would keep every instance alive. A clone of
-- the store keeps the host.
local HostTypes = require("../../HostTypes")
local StoreFormat = require("./StoreFormat")

local function attachHost(store: unknown, host: HostTypes.Host)
    local fields = store :: { [unknown]: unknown }
    fields[StoreFormat.HOST_KEY] = host
end

return attachHost
