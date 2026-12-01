-- Creates a slot or a member record of a player (`createRecordAsync`, N8, design 29.3), in steps
-- that can each be made again, so a crash after any of them leaves a state the next load of the
-- profile or of the world finishes:
--
--   0. A member record only: the player is written in the members of the world record, held
--      here, as "creating", and that save must land. A crash after it leaves a player listed
--      with no record, never a record its world does not list (`listMembers`).
--   1. The profile's index gets the entry "creating", refused past the bound of the kind, and
--      that save must land. A crash after it leaves an entry with no key: the next load of the
--      profile reads the key once and drops the entry (`completeIndex`).
--   2. The record's first load writes its key (write 1).
--   3. The entry, and the member, become "ready": written by the next saves.
--
-- Answers the session of the new record, held here. Yields.
local NamingFormat = require("../naming/NamingFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local heldSession = require("./heldSession")
local loadSession = require("../session/loadSession")
local ownedRecord = require("./ownedRecord")
local readIndex = require("./readIndex")
local readMembers = require("./readMembers")
local safeRun = require("../../libraries/safeRun")
local saveStep = require("./saveStep")
local writeIndexEntry = require("./writeIndexEntry")
local writeMember = require("./writeMember")

local function addRecord(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id
): (SessionTypes.Session?, PlayerDataTypes.Reason?)
    local owned: RecordsTypes.Owned?, wrong: PlayerDataTypes.Reason? = ownedRecord(context, id)
    local kinds = context.kinds
    local busy = context.recordsBusy
    if owned == nil or kinds == nil or busy == nil or type(id) ~= "string" then
        return nil, wrong or "WrongKind"
    elseif context.closing then
        return nil, "Closing"
    end
    local profile = heldSession(context, owned.userId)
    if profile == nil then
        return nil, "NotLoaded"
    elseif busy[id] then
        return nil, "Busy"
    end
    local index = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])
    local entry = index[owned.key]
    if entry ~= nil and entry.state == "ready" then
        return nil, "Duplicate"
    elseif entry ~= nil and entry.state == "deleting" then
        return nil, "Busy"
    end
    local slotRules, memberRules = kinds.slot, kinds.member
    local prefix = string.sub(owned.key, 1, 1)
    local most = if prefix == NamingFormat.SLOT_PREFIX and slotRules ~= nil
        then slotRules.maxSlots
        elseif memberRules ~= nil then memberRules.maxRecords
        else 0
    local count, order = 0, 0
    for key, other in index do
        order = math.max(order, other.order)
        if string.sub(key, 1, 1) == prefix then
            count += 1
        end
    end
    if entry == nil and count >= most then
        return nil, "TooMany"
    end

    busy[id] = true
    local clocks = context.services.clocks
    local started = clocks.clock()
    local function steps(): (SessionTypes.Session?, PlayerDataTypes.Reason?)
        local worldId = owned.world
        if worldId ~= nil then
            -- Step 0: the world lists the player before anything of the player exists.
            local world = heldSession(context, worldId)
            if world == nil then
                return nil, "NotLoaded"
            end
            local member = readMembers(world.zones[RecordsFormat.MEMBERS_ZONE])[string.format("%d", owned.userId)]
            if member == nil or member.state ~= "ready" then
                writeMember(world, owned.userId, { state = "creating", since = clocks.time() })
                local unsaved: PlayerDataTypes.Reason? = saveStep(context, world)
                if unsaved ~= nil then
                    return nil, unsaved
                end
            end
        end
        if entry == nil then
            -- Step 1: the index names the record before its key exists.
            writeIndexEntry(profile, owned.key, { state = "creating", order = order + 1 })
            local unsaved: PlayerDataTypes.Reason? = saveStep(context, profile)
            if unsaved ~= nil then
                return nil, unsaved
            end
        end
        if clocks.clock() - started > RecordsFormat.CREATE_DEADLINE_SECONDS then
            -- Too late to write a key the world may already have given up on.
            return nil, "Timeout"
        end
        -- Step 2: the first load writes the key.
        local session: SessionTypes.Session?, reason: PlayerDataTypes.Reason? = loadSession(context, id, nil, "ask")
        if session == nil then
            return nil, reason
        end
        -- Step 3: ready, written by the next saves.
        local now = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])[owned.key]
        if heldSession(context, owned.userId) == profile and now ~= nil then
            writeIndexEntry(profile, owned.key, { state = "ready", order = now.order })
        end
        local world = if worldId ~= nil then heldSession(context, worldId) else nil
        if world ~= nil then
            writeMember(world, owned.userId, { state = "ready", since = clocks.time() })
        end
        return session, nil
    end
    -- The mark is cleared whatever happens, and an error is reported with its stack.
    local made: SessionTypes.Session? = nil
    local refusal: PlayerDataTypes.Reason? = nil
    local failure = safeRun(function()
        made, refusal = steps()
    end)
    busy[id] = nil
    if failure ~= nil then
        context.raise(`the creation of {id} raised: {failure.traceback}`)
        return nil, "Raised"
    end
    return made, refusal
end

return addRecord
