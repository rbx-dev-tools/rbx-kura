--!nocheck
--!nolint
-- The script of a Luau execution task of the core suite (docs/bench.md, "The core on real
-- servers"): with `main.luau`, the only file that names Roblox globals. It builds the ports of the
-- core over the real engine with the core's own `createRobloxServices`, and hands them to
-- `runRole`, which is plain Luau. The runner puts `local OPTIONS = { ... }` in front of it.
--
-- It is not analysed: the bench is checked against the standard Luau platform, which knows none of
-- the globals below. Keep it to one line per engine member, with no logic of its own.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local createRobloxServices = require(ServerStorage.src.core.services.createRobloxServices)
local runRole = require(ServerStorage.bench.realcore.runRole)

local engine = {
    -- The engine of this server, found by the library itself (findRobloxEngine).
    services = createRobloxServices(),
    nowMs = function()
        return DateTime.now().UnixTimestampMillis
    end,
    encode = function(value)
        return HttpService:JSONEncode(value)
    end,
    print = print,
    budget = function(requestType)
        return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType[requestType])
    end,
}

-- selene: allow(undefined_variable)
return runRole(engine, OPTIONS)
