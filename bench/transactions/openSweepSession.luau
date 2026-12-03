-- The `open` of the sweep's ports on one simulated server: a short session on a record, through
-- the quiet load of the core (`KuraTypes.LoadMode`). Yields.
--
-- The plain load of the core asks a live holder to release its record, which a tool must never
-- do to a server with players on it. The quiet load asks nothing: it watches the holder for a
-- whole lease, takes the record over only by a write that is conditional, inside its transform,
-- on the holder being the very one it watched (a dead server), and leaves a holder that renewed
-- alone: that server resolves its own records. Reading the owner here and calling the plain load
-- after was not that: a holder that renewed between the two was asked for its record.
--
-- The key is read first for one thing only: a load creates the record of a key that holds
-- nothing, and a sweep must not. Nil with "Erased" for a record that holds nothing; nil with any
-- other reason when the record is left for a later sweep.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local readRecord = require("../../src/core/record/readRecord")
local safeRun = require("../../src/libraries/safeRun")

local PLAYER_PREFIX = "player/u"
local WORLD_PREFIX = "world/w"

-- The id of a record by its name: a user id for a player, the id of a world. Nil for any other.
local function idOf(record: string): KuraTypes.Id?
    if string.sub(record, 1, #PLAYER_PREFIX) == PLAYER_PREFIX then
        return tonumber(string.sub(record, #PLAYER_PREFIX + 1))
    elseif string.sub(record, 1, #WORLD_PREFIX) == WORLD_PREFIX and #record > #WORLD_PREFIX then
        return string.sub(record, #WORLD_PREFIX + 1)
    end
    return nil
end

local function openSweepSession(core: TradeTypes.SweepCore, record: string): (KuraTypes.Session?, string?)
    local id = idOf(record)
    local place = core.host.locate(record)
    if id == nil or place == nil then
        return nil, "Unknown"
    end
    local reached, written = false, false
    safeRun(function()
        local value = core.services.dataStores.getFresh(place.store, place.key)
        local stored = if value ~= nil then readRecord(value) else nil
        written = stored ~= nil and stored.meta.erased == nil
        reached = true
    end)
    if not reached then
        return nil, "Unreachable"
    elseif not written then
        -- A record that was never written, or was erased, holds nothing to resolve.
        return nil, "Erased"
    end
    local session, reason = core.loadQuiet(id)
    if session == nil then
        return nil, reason or "Held"
    end
    return session, nil
end

return openSweepSession
