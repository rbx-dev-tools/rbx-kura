-- The core of this repository (`src/`), in the mode given, behind the adapter interface. It adds no
-- behaviour: every member is one call of the public API (design 12).
--
-- The game reads through `read` and acts through the named operations of `gameOperations`, each
-- declared as an operation of the core on the game's one slice (`declareCoreOperations`), so the
-- saves, the lease, the handover and every change of the data are the library's. One change in
-- `CoreAdapterFormat.MIXED_STEP_EVERY` goes as an `applyAll` of an update step and the operation
-- (A19), so the sweeps run both kinds of steps on one trial state. A `beforeSave`
-- collector that changes nothing notes the value each save takes, which is what `onSave` reports.
--
-- `isActive` is `canMoveValue`: the game asks it before value leaves, which is what the answer is
-- for. The game also uses it to decide whether a player goes on playing, so a session whose value
-- cannot move for a moment (a failed save) stops acting in this bench, where a real game would only
-- close its shop. Receipts go through the receipts module of the library (`src/modules/receipts`):
-- the purchase id in the zone of the record and the grant in the same write, and
-- `PurchaseGranted` only once that write is `Saved`.
--
-- The slice carries the validation and the migrations of the build (`declareCoreSlice`), so the
-- core refuses a record it cannot take inside the load (capability `schema`). Gifts and chest
-- deposits go through `inbox.send` of the transfers module (`createCoreSend`, capability
-- `transfers`): the debit and its outbox entry in one write, the credit delivered once. The chests
-- are world records of the core, read by `readCoreWorld`; no server holds one, so a deposit waits
-- in the inbox of its chest, in transit. A teleport is `teleportAsync` (capability `teleport`),
-- and a record the library loads again by itself reaches the game through `onReloaded`. A trade is
-- one transaction of the transactions module (`createCoreTransact`, capability `transactions`),
-- and a dropped item stays in its owner's record until a pick-up, a transfer of the same inbox,
-- moves it (`createCoreDrops`, capability `drops`): the game moves no value by hand on this
-- adapter. Of the tools, only the sweep of orphan transactions is mapped (`sweepCore`, capability
-- `sweep`), and the switches of a two-step deployment (`rollOutCore`, capability `twoStep`: a
-- build with `rollout = "twoStep"` runs the switches module, `createCoreSwitches`). Not mapped yet
-- (design 12): the audit, the other tools, the limits, and the data version of the build in the
-- naming context.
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
local createCoreAudit = require("./createCoreAudit")
local createCoreModules = require("./createCoreModules")
local createCoreRecords = require("./createCoreRecords")
local createCoreRecordsLayout = require("./createCoreRecordsLayout")
local createCoreSwitches = require("./createCoreSwitches")
local createPlayerData = require("../../src/core/store/createPlayerData")
local createRateLimit = require("../../plugins/rateLimit/createRateLimit")
local createReceipts = require("../../src/modules/receipts/createReceipts")
local declareCoreOperations = require("./declareCoreOperations")
local declareCoreSlice = require("./declareCoreSlice")
local nameRecord = require("../../src/core/naming/nameRecord")
local parseName = require("../../src/core/naming/parseName")
local readCoreStored = require("./readCoreStored")
local readCoreWorld = require("./readCoreWorld")
local readGameData = require("../game/readGameData")
local rollOutCore = require("./rollOutCore")
local setCoreSwitch = require("./setCoreSwitch")
local sweepCore = require("./sweepCore")
local tamperCoreRecord = require("./tamperCoreRecord")

-- One loaded profile, as the adapter follows it.
-- The one slice of a slot and of a member record (`createCoreRecords`).
type Counter = { count: number }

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
    -- The revision of the last save whose outcome was unknown, and the one of a teleport whose
    -- write is not settled yet: when that one turns out saved, the record is loaded again.
    lastUnknown: number?,
    teleportRevision: number?,
}

-- `mode` is the rules of the records (C3). `freezeValues` is the option of the core: nil keeps its
-- default, which freezes every value handed out; false turns it off (docs/values.md compares the
-- two). The bench marks its servers as the test world, which forces the freeze (C4): with false,
-- the servers are left unmarked so the option is taken as set, as on a live server.
-- `renewSeconds` is the option of the core: nil keeps its default period. `withModules` runs the
-- switches and the audit on every server of the session mode (capabilities `switches` and `audit`).
local function createPlayerDataAdapter(
    mode: ControlTypes.Mode,
    freezeValues: boolean?,
    renewSeconds: number?,
    withModules: boolean?
): AdapterTypes.Adapter
    local modulesOn = withModules == true and mode ~= "unlocked"
    local unlocked = mode == "unlocked"
    local naming: NamingTypes.Context = {
        game = CoreAdapterFormat.GAME,
        environment = "test",
        dataVersion = CoreAdapterFormat.DATA_VERSION,
    }
    local store = buildName(naming, NamingFormat.PLAYER_KIND, nil, false).store

    -- The core on one server, with the slice and the operations of the build.
    local function start(server: WorldTypes.Server, options: AdapterTypes.BootOptions)
        local services = createBenchServices(server)
        if freezeValues == false then
            services.server.testWorld = nil
        end
        local playerData = createPlayerData({
            services = services,
            game = CoreAdapterFormat.GAME,
            dataVersion = CoreAdapterFormat.DATA_VERSION,
            environment = "test",
            mode = mode,
            freezeValues = freezeValues,
            rollout = options.build.rollout,
            budgetReserve = options.budgetReserve,
            renewSeconds = options.build.renewSeconds or renewSeconds,
            viewReadsPerMinute = options.viewReadsPerMinute,
            -- Slots and member records (N7, N8): an unlocked instance holds no value and no lease,
            -- so it keeps to profiles.
            kinds = if unlocked
                then nil
                else {
                    slot = { maxSlots = CoreAdapterFormat.MAX_SLOTS },
                    member = { maxRecords = CoreAdapterFormat.MAX_MEMBER_RECORDS },
                },
        })
        -- A build that writes in two steps asks the switches which pair each slice is saved in.
        if options.build.rollout == "twoStep" or modulesOn then
            createCoreSwitches(playerData)
        end
        local gameSlice = declareCoreSlice(playerData, options.build)
        -- Every server of the build declares the slices of its slots and member records, the tool
        -- servers too, so that no instance holds a record whose slices it does not know.
        local records = if unlocked
            then nil
            else createCoreRecords(
                playerData,
                playerData.slice<<Counter>>({
                    key = CoreAdapterFormat.SLOT_SLICE_KEY,
                    default = { count = 0 },
                    kind = "slot",
                }),
                playerData.slice<<Counter>>({
                    key = CoreAdapterFormat.MEMBER_SLICE_KEY,
                    default = { count = 0 },
                    kind = "member",
                })
            )
        return services, playerData, gameSlice, declareCoreOperations(gameSlice), records
    end

    local function boot(server: WorldTypes.Server, options: AdapterTypes.BootOptions): AdapterTypes.Library
        local _, playerData, gameSlice, operations, records = start(server, options)
        local auditSink = options.audit
        if modulesOn and auditSink ~= nil then
            createCoreAudit(playerData, gameSlice, auditSink)
        end
        -- The plug-in `rateLimit` (E6) on the gifts and the chest deposits a player sends.
        if modulesOn then
            createRateLimit(playerData, { operations = CoreAdapterFormat.LIMITED_OPERATIONS })
        end
        local current: { [number]: Held } = {}
        local bySession: { [AdapterTypes.Session]: Held } = {}
        -- The hooks of the last load of each player, and the loads the game asked for that are
        -- still running: any other `loaded` is the library loading a record again by itself.
        local hooksOf: { [number]: AdapterTypes.SessionHooks } = {}
        local loading: { [number]: boolean } = {}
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
        -- The modules that move value (design 11.3, 11.4): gifts and chest deposits through the
        -- inbox, trades through a transaction, dropped items kept in their owner's record.
        local modules = if unlocked
            then nil
            else createCoreModules(server, playerData, operations, function(session: AdapterTypes.Session): number?
                local held = bySession[session]
                return if held ~= nil and current[held.userId] == held then held.userId else nil
            end)

        -- The changes the game made on this server, which picks those that go as mixed steps.
        local applies = 0

        local function heldOf(id: PlayerDataTypes.Id): Held?
            return if type(id) == "number" then current[id] else nil
        end

        -- The core never changes a value it handed out, so the value itself is the snapshot.
        gameSlice.beforeSave(function(id: PlayerDataTypes.Id, data: GameTypes.GameData): GameTypes.GameData?
            local held = heldOf(id)
            if held ~= nil then
                held.collected = data
                held.collectedChanges = held.changes
            end
            return nil
        end)
        gameSlice.changed(function(id: PlayerDataTypes.Id)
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
            if outcome == "Unknown" then
                held.lastUnknown = revision
            end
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
            if held.teleportRevision == revision then
                -- The write of a cancelled teleport: when it had landed, the session ends on that
                -- release and the library loads the record again here.
                held.teleportRevision = nil
                local onReloading = held.hooks.onReloading
                if outcome == "Saved" and onReloading ~= nil then
                    onReloading()
                end
            end
        end)

        local function ended(id: PlayerDataTypes.Id, lost: boolean)
            local held = heldOf(id)
            if held == nil and lost and type(id) == "number" and hooksOf[id] ~= nil then
                -- No session and one lost: a record the library could not load again.
                hooksOf[id].onSessionLost()
            elseif held ~= nil and type(id) == "number" then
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

        -- The session of the adapter over a session the library holds for the player.
        local function bind(
            userId: number,
            handle: PlayerDataTypes.Session,
            hooks: AdapterTypes.SessionHooks
        ): AdapterTypes.Session?
            local loaded = playerData.read(userId, gameSlice)
            if loaded == nil then
                return nil
            end
            local held: Held = {
                handle = handle,
                userId = userId,
                data = loaded,
                hooks = hooks,
                ended = false,
                collected = nil,
                unresolved = {},
                changes = 0,
                collectedChanges = 0,
                savedChanges = 0,
                lastUnknown = nil,
                teleportRevision = nil,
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
                    applies += 1
                    if applies % CoreAdapterFormat.MIXED_STEP_EVERY ~= 0 then
                        local applied = playerData.apply(userId, operation, args)
                        read()
                        return applied.ok
                    end
                    -- A mixed change (A19): the update step copies the data, which changes no
                    -- value, and the operation runs on the copy; one refusal and neither is kept.
                    local mixed = playerData.applyAll({
                        playerData.edit(userId, gameSlice, function(data: GameTypes.GameData): GameTypes.GameData?
                            return readGameData(data) or data
                        end),
                        playerData.step(userId, operation, args),
                    })
                    read()
                    return mixed.ok
                end,
                isActive = function(): boolean
                    -- Unlocked data has no lease: the player plays on, and the moves of value the
                    -- core blocks only matter to value, which the mode does not promise.
                    return not held.ended and (unlocked or playerData.canMoveValue(userId))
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
                teleport = function(sendPlayer: () -> ()): string
                    if held.ended then
                        return "NotLoaded"
                    end
                    local result = playerData.teleportAsync(userId, function()
                        local problem: unknown = nil
                        local sent = xpcall(sendPlayer, function(raised: unknown)
                            problem = raised
                        end)
                        if not sent then
                            -- The record is released and the player stays: it is loaded again.
                            local onReloading = hooks.onReloading
                            if onReloading ~= nil then
                                onReloading()
                            end
                            error(problem, 0)
                        end
                    end, hooks.cancelled)
                    if not result.ok and result.reason == "SaveUnknown" then
                        held.teleportRevision = held.lastUnknown
                    end
                    return if result.ok then "Sent" else result.reason
                end,
                times = function(): AdapterTypes.AwayTimes
                    local info = playerData.info(userId)
                    if info == nil then
                        return {}
                    end
                    return { awaySeconds = info.awaySeconds, loaded = info.loaded, lastOwnerWrite = info.lastOwnerWrite }
                end,
            }
            bySession[session] = held
            return session
        end

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): (AdapterTypes.Session?, string?)
            hooksOf[userId] = hooks
            loading[userId] = true
            local result = playerData.loadAsync(userId, hooks.cancelled)
            loading[userId] = nil
            if not result.ok then
                return nil, result.reason
            end
            return bind(userId, result.value, hooks), nil
        end

        playerData.signals.loaded.connect(function(id)
            if type(id) ~= "number" or loading[id] then
                return
            end
            local hooks, handle = hooksOf[id], playerData.sessionOf(id)
            local onReloaded = if hooks ~= nil then hooks.onReloaded else nil
            if hooks ~= nil and handle ~= nil and onReloaded ~= nil then
                local session = bind(id, handle, hooks)
                if session ~= nil then
                    onReloaded(session)
                end
            end
        end)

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

        -- A view is `viewAsync`, the game's slice read from it.
        local function view(userId: number): AdapterTypes.ViewAnswer
            local viewed = playerData.viewAsync(userId)
            if not viewed.ok then
                return { reason = viewed.reason, exists = false, held = false, data = nil }
            end
            local seen = viewed.value
            return { reason = nil, exists = seen.exists, held = seen.held, data = seen.read(gameSlice) }
        end

        return {
            load = load,
            view = view,
            processReceipt = processReceipt,
            send = if modules then modules.send else nil,
            transact = if modules then modules.transact else nil,
            drops = if modules then modules.drops else nil,
            records = records,
        }
    end

    return {
        name = if modulesOn then `rbx-playerdata core ({mode} mode, modules)` else `rbx-playerdata core ({mode} mode)`,
        capabilities = if unlocked
            then { schema = true, view = true }
            else {
                schema = true,
                transfers = true,
                teleport = true,
                restart = true,
                transactions = true,
                drops = true,
                sweep = true,
                view = true,
                records = true,
                twoStep = true,
                awayTime = true,
                switches = modulesOn,
                audit = modulesOn,
            },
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
        renewSeconds = renewSeconds,
        readStored = readCoreStored,
        tamper = tamperCoreRecord,
        world = { store = buildName(naming, NamingFormat.WORLD_KIND, nil, false).store, read = readCoreWorld },
        decisions = if unlocked then nil else CoreAdapterFormat.DECISION_STORE,
        records = if unlocked then nil else createCoreRecordsLayout(naming),
        tools = if unlocked
            then {}
            else {
                sweep = function(server: WorldTypes.Server, ids: { string }, build: GameTypes.Build): boolean
                    local services, playerData = start(server, { build = build })
                    return sweepCore(server, playerData, services, ids)
                end,
                rollOut = function(server: WorldTypes.Server, build: GameTypes.Build, back: GameTypes.Build?): boolean
                    -- The tool reads the pairs of each build and writes the key: it saves nothing.
                    local function declared(declaring: GameTypes.Build): PlayerDataTypes.PlayerData
                        local tool = table.clone(declaring)
                        tool.rollout = "atOnce"
                        local _, playerData = start(server, { build = tool })
                        return playerData
                    end
                    return rollOutCore(server, naming, declared(build), if back then declared(back) else nil)
                end,
                setSwitch = if modulesOn
                    then function(server: WorldTypes.Server, channel: string, on: boolean): boolean
                        return setCoreSwitch(server, naming, channel, on)
                    end
                    else nil,
            },
        boot = boot,
    }
end

return createPlayerDataAdapter
