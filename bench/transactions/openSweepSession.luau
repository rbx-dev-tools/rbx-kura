-- The `open` of the sweep's ports on one simulated server: a short session on a record, through
-- the normal load of the core. Yields.
--
-- The load of the core asks a live holder to release its record, which a tool must never do to a
-- server with players on it. So the key is read first, without the cache: a record somebody
-- holds is watched for a whole lease, and it is loaded only when its holder did not renew
-- meanwhile (a dead server, which the load then takes over). A holder that renewed is left alone:
-- that server resolves its own records.
--
-- Nil with "Erased" for a record that holds nothing; nil with any other reason when the record
-- is left for a later sweep.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local SessionFormat = require("../../src/core/session/SessionFormat")
local TransferTypes = require("../transfers/TransferTypes")
local attempt = require("../../src/libraries/attempt")
local readRecord = require("../../src/core/record/readRecord")

local RECORD_PREFIX = "player/u"
-- One second more than the wait of a takeover: a live holder renewed several times by then.
local WATCH_SECONDS = SessionFormat.LEASE_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS + 1

type Read = { record: RecordTypes.Record?, reached: boolean }

local function openSweepSession(core: TransferTypes.Core, record: string): (PlayerDataTypes.Session?, string?)
    local userId = tonumber(string.sub(record, #RECORD_PREFIX + 1))
    local place = core.host.locate(record)
    if string.sub(record, 1, #RECORD_PREFIX) ~= RECORD_PREFIX or userId == nil or place == nil then
        return nil, "Unknown"
    end

    local function read(): Read
        local found: Read = { record = nil, reached = false }
        attempt(function()
            local value = core.services.dataStores.getFresh(place.store, place.key)
            found.record = if value ~= nil then readRecord(value) else nil
            found.reached = true
        end)
        return found
    end

    local first = read()
    local stored = first.record
    if not first.reached then
        return nil, "Unreachable"
    elseif stored == nil or stored.meta.erased ~= nil then
        -- A record that was never written, or was erased, holds nothing to resolve.
        return nil, "Erased"
    end
    local owner = stored.meta.owner
    if owner.sessionId ~= nil then
        core.services.tasks.wait(WATCH_SECONDS)
        local second = read()
        local later = second.record
        if not second.reached or later == nil then
            return nil, "Unreachable"
        end
        local now = later.meta.owner
        local still = now.sessionId == owner.sessionId
            and now.epoch == owner.epoch
            and now.renewCount == owner.renewCount
        if now.sessionId ~= nil and not still then
            return nil, "Held"
        end
    end
    local session = core.load(userId)
    if session == nil then
        return nil, "Held"
    end
    return session, nil
end

return openSweepSession
