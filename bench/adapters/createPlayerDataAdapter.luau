-- The core of this repository (`src/`), in the mode given, behind the adapter interface. It adds no
-- behaviour: every member is one call of the public API (design 12).
--
-- The game reads through `read` and acts through the named operations of `gameOperations`, each
-- declared as an operation of the core on the game's one slice (`declareCoreOperations`), so the
-- saves, the lease, the handover and every change of the data are the library's. A `beforeSave`
-- collector that changes nothing notes the value each save takes, which is what `onSave` reports.
--
-- `isActive` is `exitsOpen`: the game asks it before value leaves, which is what the answer is
-- for. The game also uses it to decide whether a player goes on playing, so a session whose value
-- is frozen for a moment (a failed save) stops acting in this bench, where a real game would only
-- close its shop. Receipts go through the receipts module of the library (`src/modules/receipts`):
-- the purchase id in the zone of the record and the grant in the same write, and
-- `PurchaseGranted` only once that write is `Saved`.
--
-- The slice carries the validation and the migrations of the build (`declareCoreSlice`), so the
-- core refuses a record it cannot take inside the load (capability `schema`). Gifts and chest
-- deposits go through `inbox.send` of the transfers module (`createCoreSend`, capability
-- `transfers`): the debit and its outbox entry in one write, the credit delivered once. The chests
-- are world records of the core, read by `readCoreWorld`; no server holds one, so a deposit waits
-- in the inbox of its chest, in transit. Not mapped yet (design 12): transactions, so a trade is
-- still four changes by hand; the audit, the tools, the limits, and the data version of the build
-- in the naming context.
local AdapterTypes = require("./AdapterTypes")
local ControlTypes = require("../../src/core/control/ControlTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local GameTypes = require("../game/GameTypes")
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ReceiptTypes = require("../../src/modules/receipts/ReceiptTypes")
local WorldTypes = require("../sim/WorldTypes")
local buildName = require("../../src/core/naming/buildName")
local createBenchServices = require("./createBenchServices")
local createCoreSend = require("./createCoreSend")
local createPlayerData = require("../../src/core/store/createPlayerData")
local createReceipts = require("../../src/modules/receipts/createReceipts")
local declareCoreOperations = require("./declareCoreOperations")
local declareCoreSlice = require("./declareCoreSlice")
local nameRecord = require("../../src/core/naming/nameRecord")
local parseName = require("../../src/core/naming/parseName")
local readCoreStored = require("./readCoreStored")
local readCoreWorld = require("./readCoreWorld")
local tamperCoreRecord = require("./tamperCoreRecord")

-- One loaded profile, as the adapter follows it.
type Held = {
    handle: PlayerDataTypes.Session,
    userId: number,
    -- The data as last read, which an ended session goes on answering with.
    data: GameTypes.GameData,
    hooks: AdapterTypes.SessionHooks,
    ended: boolean,
    -- The value the last save took, and the values of the saves whose outcome is unknown.
    collected: GameTypes.GameData?,
    unresolved: { [number]: GameTypes.GameData },
    -- The unlocked mode writes the slice only with a save that carries a change of it (C3): the
    -- changes made, those the last collected snapshot holds, and those a reported save carried.
    changes: number,
    collectedChanges: number,
    savedChanges: number,
}

-- `mode` is the rules of the records (C3). `freezeValues` is the option of the core: nil keeps its
-- default, which freezes every value handed out; false turns it off (docs/values.md compares the
-- two). The bench marks its servers as the test world, which forces the freeze (C4): with false,
-- the servers are left unmarked so the option is taken as set, as on a live server.
local function createPlayerDataAdapter(mode: ControlTypes.Mode, freezeValues: boolean?): AdapterTypes.Adapter
    local unlocked = mode == "unlocked"
    local naming: NamingTypes.Context = {
        game = CoreAdapterFormat.GAME,
        environment = "test",
        dataVersion = CoreAdapterFormat.DATA_VERSION,
    }
    local store = buildName(naming, NamingFormat.PLAYER_KIND, nil, false).store

    local function boot(server: WorldTypes.Server, options: AdapterTypes.BootOptions): AdapterTypes.Library
        local services = createBenchServices(server)
        if freezeValues == false then
            services.server.testWorld = nil
        end
        local playerData = createPlayerData(services, {
            game = CoreAdapterFormat.GAME,
            dataVersion = CoreAdapterFormat.DATA_VERSION,
            environment = "test",
            mode = mode,
            freezeValues = freezeValues,
        })
        local gameSlice = declareCoreSlice(playerData, options.build)
        local operations = declareCoreOperations(playerData, gameSlice)
        local current: { [number]: Held } = {}
        local bySession: { [AdapterTypes.Session]: Held } = {}
        -- The receipts module of the library (design 11.2). The grant of a purchase is the named
        -- operation the game passes with the receipt being processed.
        -- An unlocked instance holds no value, and refuses the modules that move it (C3): no
        -- receipts and no transfers there.
        local receipts = if unlocked then nil else createReceipts(playerData)
        local grants: { [string]: () -> boolean } = {}
        if receipts ~= nil then
            receipts.handleWith(CoreAdapterFormat.PRODUCT, function(receipt: ReceiptTypes.ReceiptInfo): boolean
                local grant = grants[receipt.PurchaseId]
                return grant ~= nil and grant()
            end)
        end
        -- The transfers module of the library (design 11.3): gifts and chest deposits.
        local send = if unlocked
            then nil
            else createCoreSend(playerData, operations, function(session: AdapterTypes.Session): number?
                local held = bySession[session]
                return if held ~= nil and current[held.userId] == held then held.userId else nil
            end)

        local function heldOf(id: PlayerDataTypes.Id): Held?
            return if type(id) == "number" then current[id] else nil
        end

        -- The core never changes a value it handed out, so the value itself is the snapshot.
        playerData.beforeSave(gameSlice, function(id: PlayerDataTypes.Id, data: GameTypes.GameData): GameTypes.GameData?
            local held = heldOf(id)
            if held ~= nil then
                held.collected = data
                held.collectedChanges = held.changes
            end
            return nil
        end)
        playerData.changed(gameSlice, function(id: PlayerDataTypes.Id)
            local held = heldOf(id)
            if held ~= nil then
                held.changes += 1
            end
        end)
        -- What a save stored: the snapshot, or, in the unlocked mode, nothing of the slice when no
        -- change of it was left to carry, since that mode then keeps the key's value (C3).
        local function claimed(held: Held, snapshot: GameTypes.GameData?): GameTypes.GameData?
            if not unlocked then
                return snapshot
            elseif held.collectedChanges > held.savedChanges then
                held.savedChanges = held.collectedChanges
                return snapshot
            end
            return nil
        end
        playerData.signals.saved.connect(function(id, outcome, revision)
            local held = heldOf(id)
            if held == nil then
                return
            end
            local snapshot = held.collected
            if outcome == "Unknown" and snapshot ~= nil then
                held.unresolved[revision] = snapshot
            end
            held.hooks.onSave(outcome, if outcome == "Saved" then claimed(held, snapshot) else nil, tostring(revision))
        end)
        playerData.signals.saveResolved.connect(function(id, revision, outcome)
            local held = heldOf(id)
            if held == nil then
                return
            end
            local snapshot = held.unresolved[revision]
            held.unresolved[revision] = nil
            if outcome == "Saved" and snapshot ~= nil then
                held.hooks.onSave("Saved", claimed(held, snapshot), tostring(revision))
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

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): (AdapterTypes.Session?, string?)
            local result = playerData.loadAsync(userId, hooks.cancelled)
            if not result.ok then
                return nil, result.reason
            end
            local loaded = playerData.read(userId, gameSlice)
            if loaded == nil then
                return nil, nil
            end
            local held: Held = {
                handle = result.value,
                userId = userId,
                data = loaded,
                hooks = hooks,
                ended = false,
                collected = nil,
                unresolved = {},
                changes = 0,
                collectedChanges = 0,
                savedChanges = 0,
            }
            current[userId] = held

            local function read(): GameTypes.GameData
                if not held.ended then
                    held.data = playerData.read(userId, gameSlice) or held.data
                end
                return held.data
            end

            local session: AdapterTypes.Session = {
                read = read,
                apply = function(name: string, args: GameTypes.OperationArgs): boolean
                    local operation = operations[name]
                    if held.ended or operation == nil then
                        return false
                    end
                    local applied = playerData.apply(userId, operation, args)
                    read()
                    return applied.ok
                end,
                isActive = function(): boolean
                    -- Unlocked data has no value to freeze: the player plays on, and the exits the
                    -- core keeps closed only matter to value, which the mode does not promise.
                    return not held.ended and (unlocked or playerData.exitsOpen(userId))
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
            return session, nil
        end

        local function processReceipt(
            session: AdapterTypes.Session,
            purchaseId: string,
            operation: string,
            args: GameTypes.OperationArgs
        ): GameTypes.ReceiptAnswer
            local held = bySession[session]
            if receipts == nil or held == nil or held.ended or current[held.userId] ~= held then
                return "NotProcessedYet"
            end
            -- The module calls the grant at once, inside `process`, or not at all.
            grants[purchaseId] = function(): boolean
                return session.apply(operation, args)
            end
            local receipt: ReceiptTypes.ReceiptInfo =
                { PurchaseId = purchaseId, PlayerId = held.userId, ProductId = CoreAdapterFormat.PRODUCT }
            local answer: GameTypes.ReceiptAnswer = receipts.process(receipt)
            grants[purchaseId] = nil
            return answer
        end

        return { load = load, processReceipt = processReceipt, send = send }
    end

    return {
        name = `rbx-playerdata core ({mode} mode)`,
        capabilities = if unlocked then { schema = true } else { schema = true, transfers = true },
        -- What `unlocked` keeps (requirement C3); the session mode claims every requirement.
        states = if unlocked then CoreAdapterFormat.UNLOCKED_STATES else nil,
        store = store,
        keyOf = function(userId: number): string
            return nameRecord(naming, userId, false).key
        end,
        userOf = function(key: string): number?
            local _, _, subject = parseName({ store = store, key = key })
            return if subject ~= nil and subject.kind == "player" then subject.userId else nil
        end,
        locksInKey = not unlocked,
        readStored = readCoreStored,
        tamper = tamperCoreRecord,
        world = { store = buildName(naming, NamingFormat.WORLD_KIND, nil, false).store, read = readCoreWorld },
        tools = {},
        boot = boot,
    }
end

return createPlayerDataAdapter
