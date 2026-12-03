-- What every instance over one engine shares (requirement E3, design 23.4, 29.2): the write
-- window and the throttle pause of the server, and its memory stores. `createRobloxServices` builds
-- new services at each call, so a game with two stores and no `services` option (its players and
-- its worlds, each `Kura.createStore` with its own name) would otherwise give each the whole
-- allowance, and each its own copy of the memory stores.
--
-- The one table of the library kept across calls, and it is why: two calls share only the engine.
-- It is keyed by the engine's DataModel and weak, so nothing is kept for an engine no one holds,
-- and two engines (the servers of the bench, the fakes of the specs) still share nothing.
local LibraryFormat = require("../../libraries/LibraryFormat")
local ServiceTypes = require("./ServiceTypes")
local createMemoryStores = require("./createMemoryStores")

local byEngine: { [unknown]: ServiceTypes.ServerShare } = {}
setmetatable(byEngine, LibraryFormat.WEAK_KEYS)

local function serverShareOf(game: unknown, time: () -> number): ServiceTypes.ServerShare
    local known = byEngine[game]
    if known ~= nil then
        return known
    end
    local made: ServiceTypes.ServerShare = {
        writes = { sent = {}, pausedUntil = 0 },
        memoryStores = createMemoryStores(time),
    }
    byEngine[game] = made
    return made
end

return serverShareOf
