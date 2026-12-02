-- Builds one kind of shared data on an instance of the core (requirement P6, design 34): registers
-- the plug-in of its zone in the players' records and returns the typed handle of the kind.
--
--   type Guild = { bank: number, members: { [string]: boolean } }
--   local guilds = createShared(playerData, { kind = "guild", default = { bank = 0, members = {} } :: Guild })
--   local deposit = guilds.operation({ name = "Guild.deposit", run = ..., take = takeCoins })
--   guilds.applyFor(player.UserId, guildId, deposit, { amount = 50 })
--
-- Before any record is loaded, as every module. An `unlocked` instance refuses it: the kind moves
-- value between a player's record and the shared key (C3).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local ackOf = require("./ackOf")
local applyFor = require("./applyFor")
local applyServer = require("./applyServer")
local carryData = require("../../libraries/carryData")
local carryTypes = require("../../libraries/carryTypes")
local closeShared = require("./closeShared")
local deepCopy = require("../../libraries/deepCopy")
local eraseShared = require("./eraseShared")
local estimateBytes = require("../../libraries/estimateBytes")
local inferValidator = require("../../core/slices/inferValidator")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")
local newWriterId = require("./newWriterId")
local queueIntents = require("./queueIntents")
local readSharedAsync = require("./readSharedAsync")
local readZone = require("./readZone")
local settleSaved = require("./settleSaved")

type Erased = (data: unknown, args: unknown) -> (unknown, unknown)

local function positive(value: number?, default: number, what: string): number
    if value == nil then
        return default
    elseif type(value) ~= "number" or value <= 0 or value ~= value then
        error(`createShared: {what} must be a positive number`, 0)
    end
    return value
end

local function createShared<T>(
    playerData: PlayerDataTypes.PlayerData,
    definition: SharedTypes.Definition<T>
): SharedTypes.Shared<T>
    local host = playerData.host
    for field in definition :: { [unknown]: unknown } do
        if type(field) ~= "string" or not SharedFormat.OPTIONS[field] then
            error(`createShared: unknown option "{tostring(field)}"`, 0)
        end
    end
    local kind = definition.kind
    if type(kind) ~= "string" or string.match(kind, SharedFormat.KIND_PATTERN) == nil then
        error("createShared: `kind` may only hold letters, digits, underscores and dashes", 0)
    end
    local storable, problem = isStorable(definition.default, { refuseBuffers = true })
    if not storable then
        error(`createShared: the default of "{kind}" is not storable: {problem}`, 0)
    end
    local default = deepCopy(definition.default)
    local services = host.services
    local storeKind = SharedFormat.STORE_PREFIX .. kind
    local store = host.nameStore(storeKind, nil).store
    local validate = inferValidator(default)
    local encode = services.json
    local state: SharedTypes.State = {
        host = host,
        kind = kind,
        zone = SharedFormat.ZONE_PREFIX .. kind,
        store = store,
        keyOf = function(sharedId: string): string
            if type(sharedId) ~= "string" then
                error(`shared {kind}: the id must be a string`, 0)
            end
            return host.nameStore(storeKind, { kind = "world", id = sharedId }).key
        end,
        rules = {
            run = {},
            default = default,
            validate = validate,
            maxBytes = positive(definition.maxBytes, SharedFormat.MAX_BYTES, "maxBytes"),
            maxWriters = positive(definition.maxWriters, SharedFormat.MAX_WRITERS, "maxWriters"),
            measure = function(value: unknown): number
                if encode == nil then
                    return estimateBytes(value)
                end
                return measureBytes(value, encode.encode)
            end,
        },
        declared = {},
        forget = nil,
        limits = {
            flushSeconds = positive(definition.flushSeconds, SharedFormat.FLUSH_SECONDS, "flushSeconds"),
            readSeconds = positive(definition.readSeconds, SharedFormat.READ_SECONDS, "readSeconds"),
            maxPending = positive(definition.maxPending, SharedFormat.MAX_PENDING, "maxPending"),
            maxIntents = positive(definition.maxIntents, SharedFormat.MAX_INTENTS, "maxIntents"),
        },
        writer = newWriterId(services.server.jobId),
        nextSeq = 1,
        newWriter = function(): string
            return newWriterId(services.server.jobId)
        end,
        queues = {},
        seen = {},
        reading = {},
        queued = {},
        saving = {},
        acks = {},
        settled = {},
        closing = false,
        controls = {},
        -- Set below, once `state` exists.
        requeue = function(_session: PlayerDataTypes.Session) end,
        handles = {},
        raise = services.report.fail,
    }
    state.requeue = function(session: PlayerDataTypes.Session)
        local zone = readZone(host.zone(session, state.zone))
        if zone ~= nil and host.isHeld(session) then
            queueIntents(state, session, zone, true, true)
        end
    end

    host.register({
        name = state.zone,
        movesValue = true,
        zones = { state.zone },
        -- An owner zone: what memory holds is what the record keeps.
        merge = function(_zone: string, _stored: unknown, memory: unknown): unknown
            return memory
        end,
        afterSave = function(
            session: PlayerDataTypes.Session,
            outcome: PlayerDataTypes.SaveOutcome,
            _seen: { [string]: unknown },
            save: PlayerDataTypes.SaveContext
        )
            settleSaved(state, session, outcome, save)
        end,
        resolveOnLoad = function(session: PlayerDataTypes.Session, seen: { [string]: unknown }): boolean
            local zone = readZone(seen[state.zone])
            if zone ~= nil then
                state.acks[zone.writer] = math.max(state.acks[zone.writer] or 0, ackOf(zone))
                queueIntents(state, session, zone, true, true)
            end
            return true
        end,
        beforeClose = function()
            closeShared(state)
        end,
    })
    host.ended(function(session: PlayerDataTypes.Session)
        local id = session.sessionId
        state.queued[id] = nil
        state.saving[id] = nil
        local prefix = id .. "#"
        for key, control in state.controls do
            if string.sub(key, 1, #prefix) == prefix then
                state.controls[key] = nil
                control.settle("unresolved", { ok = false, reason = "SessionEnded" })
            end
        end
    end)

    local function nameOf(operation: { name: string, kind: string }): string
        if operation.kind ~= kind or state.handles[operation.name] ~= operation then
            error(`shared {kind}: "{operation.name}" is not an operation of this kind`, 0)
        end
        return operation.name
    end

    local shared: SharedTypes.Shared<T> = {
        kind = kind,
        default = definition.default,
        operation = function<A, R>(declared: SharedTypes.OperationDefinition<T, A, R>): SharedTypes.Operation<A, R, T>
            local name = declared.name
            if type(name) ~= "string" or name == "" or state.declared[name] ~= nil then
                error(`shared {kind}: the operation name "{tostring(name)}" is empty or taken`, 0)
            elseif type(declared.run) ~= "function" then
                error(`shared {kind}: the operation "{name}" has no run`, 0)
            end
            -- T, A and R are erased for the transform, which hands `run` the value of this kind.
            local run = (declared.run :: unknown) :: Erased
            state.rules.run[name] = run
            state.declared[name] = {
                name = name,
                run = run,
            }
            -- Instantiated through typed locals: the old solver wants a field to match exactly.
            local sample: (args: A) -> R = carryTypes
            local dataSample: () -> T = carryData
            local handle: SharedTypes.Operation<A, R, T> =
                { name = name, kind = kind, sample = sample, dataSample = dataSample }
            state.handles[name] = handle
            return handle
        end,
        withPlayer = function<A, R>(operation: SharedTypes.Operation<A, R, T>, player: SharedTypes.PlayerSide<A>)
            local declared = state.declared[nameOf(operation)]
            if declared.take ~= nil or declared.give ~= nil or declared.giveBack ~= nil then
                error(`shared {kind}: "{declared.name}" has its side on the player already`, 0)
            end
            local take, give, giveBack = player.take, player.give, player.giveBack
            declared.take = if take ~= nil then take.name else nil
            declared.give = if give ~= nil then give.name else nil
            declared.giveBack = if giveBack ~= nil then giveBack.name else nil
        end,
        forget = function(forget: (data: T, userId: number) -> T?)
            if state.forget ~= nil then
                error(`shared {kind}: forget is declared twice`, 0)
            end
            -- T is erased for the transform, which hands `forget` the value of this kind.
            local erased = (forget :: unknown) :: (data: unknown, userId: number) -> unknown
            state.forget = erased
            state.rules.run[SharedFormat.FORGET_OPERATION] = function(
                data: unknown,
                userId: unknown
            ): (unknown, unknown)
                if type(userId) ~= "number" then
                    return nil, "the user id is not a number"
                end
                local forgotten = erased(data, userId)
                return if forgotten == nil then data else forgotten, nil
            end
            state.declared[SharedFormat.FORGET_OPERATION] =
                { name = SharedFormat.FORGET_OPERATION, run = state.rules.run[SharedFormat.FORGET_OPERATION] }
        end,
        apply = function<A, R>(
            sharedId: string,
            operation: SharedTypes.Operation<A, R, T>,
            args: A
        ): PlayerDataTypes.Pending<nil>
            local name = nameOf(operation)
            local declared = state.declared[name]
            if declared.take ~= nil or declared.give ~= nil or declared.giveBack ~= nil then
                error(`shared {kind}: "{name}" moves value with a player: use applyFor`, 0)
            end
            return applyServer(state, sharedId, name, args)
        end,
        applyFor = function<A, R>(
            id: PlayerDataTypes.Id,
            sharedId: string,
            operation: SharedTypes.Operation<A, R, T>,
            args: A
        ): PlayerDataTypes.Pending<nil>
            return applyFor(state, id, sharedId, nameOf(operation), args)
        end,
        read = function(sharedId: string): T?
            local seen = state.seen[sharedId]
            -- The value this kind stored, filled from its default and checked by its validator.
            return if seen ~= nil then (seen.data :: unknown) :: T? else nil
        end,
        readAsync = function(sharedId: string): PlayerDataTypes.Result<T>
            local answer = readSharedAsync(state, sharedId)
            -- As `read`: a value of this kind.
            return (answer :: unknown) :: PlayerDataTypes.Result<T>
        end,
        forgetAsync = function(sharedId: string, userId: number): PlayerDataTypes.Result<nil>
            if state.forget == nil then
                error(`shared {kind}: forgetAsync needs forget to be declared`, 0)
            end
            return applyServer(state, sharedId, SharedFormat.FORGET_OPERATION, userId).await()
        end,
        eraseAsync = function(sharedId: string): PlayerDataTypes.Result<nil>
            return eraseShared(state, sharedId)
        end,
    }
    return shared
end

return createShared
