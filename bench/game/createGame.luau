-- The test game of one server, on top of the adapter: it loads a profile when a player joins, lets
-- the player act while the session lives, releases on leave, answers receipts, and shuts down.
-- It is written as a careful game would be: state keyed by user id, one visit at a time per player,
-- the session checked before value leaves, the player sent away when the session is lost, and a
-- record validated and migrated by hand when the library does not do it.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")
local gameActions = require("./gameActions")
local playTurn = require("./playTurn")
local prepareByHand = require("./prepareByHand")
local sortedKeys = require("./sortedKeys")

-- What the library tells of the time away of a session (capability `awayTime`, A20), for the
-- `loaded` event; nil without the capability.
local function timesOf(session: AdapterTypes.Session): AdapterTypes.AwayTimes?
    local times = session.times
    return if times ~= nil then times() else nil
end

local function createGame(
    world: WorldTypes.World,
    server: WorldTypes.Server,
    adapter: AdapterTypes.Adapter,
    platform: GameTypes.Platform,
    build: GameTypes.Build
): GameTypes.Game
    local history = world.history
    local slots: { [number]: GameContextTypes.Slot } = {}
    local context: GameContextTypes.Context = {
        world = world,
        server = server,
        adapter = adapter,
        platform = platform,
        random = world.gameRandom,
        build = build,
        library = nil,
        slots = slots,
        floor = {},
        record = function(userId: number, fields: SimTypes.EventFields)
            fields.server = server.name
            fields.user = userId
            fields.ghost = platform.whereIs(userId) ~= server.name
            history.record(fields)
        end,
    }
    history.record({
        kind = "build",
        server = server.name,
        id = build.name,
        amount = build.storeVersion,
        result = if build.acknowledgedReset then "reset" else nil,
        detail = table.concat(build.migrations, ","),
    })
    if build.freshOnJoin and adapter.capabilities.freshOnJoin then
        -- Every join here but a teleport arrival starts from the defaults (A34, `readFacts`).
        history.record({ kind = "freshOnJoin", server = server.name })
    end
    server.spawn(function()
        context.library = adapter.boot(server, {
            build = build,
            passCheck = if adapter.capabilities.passes then platform.passOf else nil,
            audit = if adapter.capabilities.audit
                then function(event: AdapterTypes.AuditEvent)
                    history.record({
                        kind = "audit",
                        server = server.name,
                        user = event.userId,
                        id = event.operation,
                        amount = event.coins,
                    })
                end
                else nil,
        })
    end)

    local function close(slot: GameContextTypes.Slot)
        slot.session = nil
        slot.done = true
        if slots[slot.userId] == slot then
            slots[slot.userId] = nil
        end
    end

    local function drive(slot: GameContextTypes.Slot, session: AdapterTypes.Session)
        while slot.session == session and not slot.left and session.isActive() do
            server.sleep(context.random.range(GameFormat.TURN_MIN_SECONDS, GameFormat.TURN_MAX_SECONDS))
            if slot.session ~= session or slot.left then
                break
            end
            playTurn(context, slot, session)
        end
    end

    local function release(slot: GameContextTypes.Slot, session: AdapterTypes.Session)
        context.record(slot.userId, { kind = "releaseStart" })
        local result = session.release()
        context.record(slot.userId, { kind = "releaseEnd", result = result })
        context.record(slot.userId, { kind = "sessionEnd", detail = "released" })
        close(slot)
    end

    local function sendAway(slot: GameContextTypes.Slot)
        if not slot.left then
            server.playerLeft(slot.userId)
            platform.kicked(slot.userId, server.name)
        end
    end

    -- The Player objects that left before their visit had a slot: their arrival still waits for
    -- an earlier visit of the same player to be over.
    local leftEarly: { [string]: boolean } = {}

    local function join(userId: number, instance: string)
        context.record(userId, { kind = "join", id = instance })
        server.playerJoined(userId)
        -- One visit per player and per server: a rejoin waits for the previous visit to be over,
        -- whatever Player object it belonged to.
        while context.library == nil or slots[userId] ~= nil do
            server.sleep(SimFormat.FRAME_SECONDS)
        end
        if leftEarly[instance] then
            -- That Player object is gone already: nothing is loaded for it.
            leftEarly[instance] = nil
            return
        end
        local library = context.library
        if library == nil then
            return
        end
        local slot: GameContextTypes.Slot = { userId = userId, instance = instance, left = false, done = false }
        slots[userId] = slot
        context.record(userId, { kind = "loadStart" })
        local session, refusal = library.load(userId, {
            onSave = function(result, saved, revision)
                context.record(userId, { kind = "save", result = result, value = saved, id = revision })
            end,
            onSessionLost = function()
                if slot.done then
                    return
                end
                context.record(userId, { kind = "sessionEnd", detail = "lost" })
                close(slot)
                server.playerLeft(userId)
                platform.kicked(userId, server.name)
            end,
            cancelled = function(): boolean
                return slot.left
            end,
            -- The record was released for a teleport that did not happen: the library loads it
            -- again here, a new session of the same visit.
            onReloading = function()
                if slot.done or slot.left then
                    return
                end
                if slot.session ~= nil then
                    context.record(userId, { kind = "sessionEnd", detail = "released" })
                    slot.session = nil
                end
                context.record(userId, { kind = "loadStart" })
            end,
            onReloaded = function(reloaded: AdapterTypes.Session)
                if slot.done or slot.left then
                    return
                end
                slot.session = reloaded
                context.record(userId, { kind = "loaded", amount = reloaded.read().earned, value = timesOf(reloaded) })
                server.spawn(drive, slot, reloaded)
            end,
        })
        if session == nil then
            context.record(userId, {
                kind = "loadFailed",
                detail = if slot.left then "cancelled" else "failed",
                result = refusal,
            })
            close(slot)
            sendAway(slot)
            return
        end
        if slot.done then
            return
        end
        if not adapter.capabilities.schema then
            local reason = prepareByHand(build, session)
            if reason ~= nil then
                context.record(userId, { kind = "loadFailed", detail = "failed", result = reason })
                release(slot, session)
                sendAway(slot)
                return
            end
        end
        slot.session = session
        context.record(userId, { kind = "loaded", amount = session.read().earned, value = timesOf(session) })
        if slot.left then
            release(slot, session)
            return
        end
        server.spawn(drive, slot, session)
        platform.replayReceipts(userId)
    end

    local function leave(userId: number, instance: string)
        local slot = slots[userId]
        if slot == nil or slot.instance ~= instance then
            -- A visit that has no slot yet: its arrival is told when its turn comes.
            leftEarly[instance] = true
            return
        elseif slot.left then
            return
        end
        slot.left = true
        context.record(userId, { kind = "leave", id = instance })
        server.playerLeft(userId)
        local session = slot.session
        if session ~= nil then
            release(slot, session)
        end
    end

    local function teleport(userId: number, instance: string, send: () -> ()): string
        local slot = slots[userId]
        local session = if slot then slot.session else nil
        local teleportSession = if session then session.teleport else nil
        if slot == nil or slot.instance ~= instance or slot.left or session == nil or teleportSession == nil then
            return "NotLoaded"
        end
        context.record(userId, { kind = "teleportStart" })
        local result = teleportSession(function()
            -- The library says the record is saved and released: this session is over.
            context.record(userId, { kind = "sessionEnd", detail = "released" })
            slot.session = nil
            send()
        end)
        context.record(userId, { kind = "teleportEnd", result = result })
        if result == "Sent" then
            slot.left = true
            close(slot)
            server.playerLeft(userId)
        end
        return result
    end

    return {
        server = server.name,
        join = join,
        records = function(): GameTypes.RecordsPort?
            local library = context.library
            return if library ~= nil then library.records else nil
        end,
        leave = leave,
        teleport = teleport,
        teleportFailed = join,
        isServing = function(userId: number): boolean
            local slot = slots[userId]
            return slot ~= nil and slot.session ~= nil and slot.session.isActive()
        end,
        processReceipt = function(userId: number, purchaseId: string): GameTypes.ReceiptAnswer
            local slot = slots[userId]
            local session = if slot then slot.session else nil
            local library = context.library
            if session == nil or library == nil then
                return "NotProcessedYet"
            end
            return library.processReceipt(session, purchaseId, "grantPurchase", { id = purchaseId })
        end,
        passPrompted = function(userId: number)
            local library = context.library
            local refreshPasses = if library ~= nil then library.refreshPasses else nil
            local slot = slots[userId]
            if refreshPasses ~= nil and slot ~= nil and slot.session ~= nil then
                context.record(userId, { kind = "passPrompted" })
                refreshPasses(userId)
            end
        end,
        act = function(userId: number, action: string, args: GameTypes.ActionArgs?)
            local slot = slots[userId]
            local session = if slot then slot.session else nil
            if slot ~= nil and session ~= nil then
                gameActions[action](context, slot, session, args)
            end
        end,
        shutdown = function()
            for _, userId in sortedKeys(slots) do
                server.spawn(leave, userId, slots[userId].instance)
            end
            server.shutdown()
        end,
    }
end

return createGame
