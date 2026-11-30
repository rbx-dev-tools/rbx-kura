-- The core of this repository (`src/`), session mode, behind the adapter interface. It adds no
-- behaviour: every member is one call of the public API (design 12).
--
-- The test game changes `session.data` in place, and the library keeps immutable values that
-- change through `update` and operations. Until the interface grows named operations, the two
-- meet through the hook the library has for state a game keeps elsewhere: `beforeSave` hands the
-- live table to each save as a copy. So the saves, the lease and the handover are the library's,
-- and the game's actions are not operations yet: nothing here measures totals.
--
-- `isActive` is `exitsOpen`: the game asks it before value leaves, which is what the answer is
-- for. The game also uses it to decide whether a player goes on playing, so a session whose value
-- is frozen for a moment (a failed save) stops acting in this bench, where a real game would only
-- close its shop. Receipts follow the pattern the design gives the receipts module: the grant in
-- memory, then `PurchaseGranted` only once a save that holds it is `Saved`.
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local WorldTypes = require("../sim/WorldTypes")
local buildName = require("../../src/core/naming/buildName")
local createBenchServices = require("./createBenchServices")
local createPlayerData = require("../../src/core/store/createPlayerData")
local createTemplate = require("../game/createTemplate")
local nameRecord = require("../../src/core/naming/nameRecord")
local parseName = require("../../src/core/naming/parseName")
local parseSessionId = require("../../src/core/naming/parseSessionId")
local readGameData = require("../game/readGameData")
local readRecord = require("../../src/core/record/readRecord")

local GAME = "bench"
local DATA_VERSION = 1
local SLICE_KEY = "game"

-- One loaded profile, as the adapter follows it.
type Held = {
    handle: PlayerDataTypes.Session,
    data: GameTypes.GameData,
    hooks: AdapterTypes.SessionHooks,
    ended: boolean,
    -- The copy the last snapshot took, and the copies of the saves whose outcome is unknown.
    collected: GameTypes.GameData?,
    unresolved: { [number]: GameTypes.GameData },
    lastSaved: GameTypes.GameData?,
}

-- `freezeValues` is the option of the core: off here by default, as in production (the bench is
-- not Studio); on, every value handed out is deep-frozen (docs/values.md measures what it costs).
local function createPlayerDataAdapter(freezeValues: boolean?): AdapterTypes.Adapter
    local naming: NamingTypes.Context = { game = GAME, environment = "test", dataVersion = DATA_VERSION }
    local store = buildName(naming, NamingFormat.PLAYER_KIND, nil, false).store

    local function readStored(value: unknown): AdapterTypes.StoredProfile
        local record = readRecord(value)
        if record == nil then
            return {}
        end
        local owner, last = record.meta.owner, record.meta.lastSession
        local holder: string? = nil
        if owner.sessionId ~= nil then
            holder = parseSessionId(owner.sessionId)
        end
        local stored = record.data[SLICE_KEY]
        return {
            data = if stored ~= nil then readGameData(stored) else nil,
            holder = holder,
            epoch = owner.epoch,
            lastSession = if last then { session = last.session, revision = tostring(last.revision) } else nil,
        }
    end

    local function boot(server: WorldTypes.Server): AdapterTypes.Library
        local playerData = createPlayerData(createBenchServices(server), {
            game = GAME,
            dataVersion = DATA_VERSION,
            environment = "test",
            freezeValues = freezeValues,
        })
        local gameSlice = playerData.slice({
            key = SLICE_KEY,
            default = createTemplate(),
            validate = function(value: unknown): boolean
                return readGameData(value) ~= nil
            end,
        })
        local current: { [number]: Held } = {}
        local bySession: { [AdapterTypes.Session]: Held } = {}

        local function heldOf(id: PlayerDataTypes.Id): Held?
            return if type(id) == "number" then current[id] else nil
        end

        playerData.beforeSave(gameSlice, function(id: PlayerDataTypes.Id, _: GameTypes.GameData): GameTypes.GameData?
            local held = heldOf(id)
            if held == nil then
                return nil
            end
            -- The reader builds every table anew: a copy the game cannot reach.
            local copy = readGameData(held.data)
            held.collected = copy
            return copy
        end)
        playerData.signals.saved.connect(function(id, outcome, revision)
            local held = heldOf(id)
            if held == nil then
                return
            end
            local snapshot = held.collected
            if outcome == "Saved" then
                held.lastSaved = snapshot
            elseif outcome == "Unknown" and snapshot ~= nil then
                held.unresolved[revision] = snapshot
            end
            held.hooks.onSave(outcome, if outcome == "Saved" then snapshot else nil, tostring(revision))
        end)
        playerData.signals.saveResolved.connect(function(id, revision, outcome)
            local held = heldOf(id)
            if held == nil then
                return
            end
            local snapshot = held.unresolved[revision]
            held.unresolved[revision] = nil
            if outcome == "Saved" and snapshot ~= nil then
                held.hooks.onSave("Saved", snapshot, tostring(revision))
            end
        end)

        local function ended(id: PlayerDataTypes.Id, lost: boolean)
            local held = heldOf(id)
            if held ~= nil and type(id) == "number" then
                current[id] = nil
                held.ended = true
                if lost then
                    held.hooks.onSessionLost()
                end
            end
        end
        playerData.signals.sessionLost.connect(function(id)
            ended(id, true)
        end)
        playerData.signals.released.connect(function(id, how)
            -- "Requested": another server asked for the record, the game did not.
            ended(id, how == "Requested")
        end)

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): AdapterTypes.Session?
            local result = playerData.loadAsync(userId, hooks.cancelled)
            if not result.ok then
                return nil
            end
            local loaded = playerData.read(userId, gameSlice)
            if loaded == nil then
                return nil
            end
            local data = readGameData(loaded) or createTemplate()
            local held: Held = {
                handle = result.value,
                data = data,
                hooks = hooks,
                ended = false,
                collected = nil,
                unresolved = {},
                lastSaved = nil,
            }
            current[userId] = held
            local session: AdapterTypes.Session = {
                data = data,
                isActive = function(): boolean
                    return not held.ended and playerData.exitsOpen(userId)
                end,
                save = function(): AdapterTypes.SaveResult
                    if held.ended then
                        return "NotOwned"
                    end
                    return playerData.saveAsync(userId)
                end,
                release = function(): AdapterTypes.SaveResult
                    return playerData.releaseAsync(held.handle)
                end,
            }
            bySession[session] = held
            return session
        end

        local function processReceipt(
            session: AdapterTypes.Session,
            purchaseId: string,
            grant: (data: GameTypes.GameData) -> ()
        ): GameTypes.ReceiptAnswer
            local held = bySession[session]
            if held == nil or not session.isActive() then
                return "NotProcessedYet"
            end
            if session.data.purchases[purchaseId] == nil then
                grant(session.data)
            end
            local saved = held.lastSaved
            if saved ~= nil and saved.purchases[purchaseId] ~= nil then
                return "PurchaseGranted"
            end
            return if session.save() == "Saved" then "PurchaseGranted" else "NotProcessedYet"
        end

        return { load = load, processReceipt = processReceipt }
    end

    return {
        name = "rbx-playerdata core (session mode)",
        hasTransactions = false,
        store = store,
        keyOf = function(userId: number): string
            return nameRecord(naming, userId, false).key
        end,
        userOf = function(key: string): number?
            local _, _, subject = parseName({ store = store, key = key })
            return if subject ~= nil and subject.kind == "player" then subject.userId else nil
        end,
        locksInKey = true,
        readStored = readStored,
        boot = boot,
    }
end

return createPlayerDataAdapter
