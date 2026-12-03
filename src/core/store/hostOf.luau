-- The host of an instance (design 11.1), `Kura.internal.hostOf`: what a module of this repository
-- reaches the core through, outside the 1.0 promise. Raises for a value that is not a store.
local HostTypes = require("../../HostTypes")
local StoreFormat = require("./StoreFormat")

local function hostOf(store: unknown): HostTypes.Host
    local host: unknown = nil
    if type(store) == "table" then
        local fields = (store :: unknown) :: { [unknown]: unknown }
        host = fields[StoreFormat.HOST_KEY]
    end
    if host == nil then
        error("hostOf: the value is not a store of this library", 2)
    end
    -- Only `attachHost` writes under this key, and it takes a host.
    return host :: HostTypes.Host
end

return hostOf
