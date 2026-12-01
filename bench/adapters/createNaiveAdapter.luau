-- A deliberately broken save module, much like a hand-rolled one: it reads with GetAsync, saves the
-- whole profile with SetAsync every 30 seconds and on leave, keeps no lock, and starts from the
-- template when the read fails. It exists to prove that the invariant checker bites: it must
-- violate P1, T1 and E5. Its "transaction" is two writes one after the other, and the variant
-- `modules` adds transfers, an audit and tools of the same making (see `NaiveTypes`).
local AdapterTypes = require("./AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local GameTypes = require("../game/GameTypes")
local NaiveTypes = require("./NaiveTypes")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local createNaiveSend = require("./createNaiveSend")
local createNaiveTools = require("./createNaiveTools")
local createTemplate = require("../game/createTemplate")
local deepCopy = require("../../src/libraries/deepCopy")
local gameOperations = require("../game/gameOperations")
local inspectGameData = require("../game/inspectGameData")
local readGameData = require("../game/readGameData")

local STORE = "NaiveData"
local SAVE_PERIOD_SECONDS = 30
local NAMES: { [NaiveTypes.Variant]: string } = {
    plain = "Naive",
    transact = "Naive with transactions",
    modules = "Naive with modules",
}

local function createNaiveAdapter(variant: NaiveTypes.Variant): AdapterTypes.Adapter
    local modules = variant == "modules"

    local function boot(server: WorldTypes.Server, options: AdapterTypes.BootOptions): AdapterTypes.Library
        local store: DataStoreTypes.DataStore = server.getDataStore(STORE)
        local held: { [AdapterTypes.Session]: NaiveTypes.Held } = {}
        local byUser: { [number]: NaiveTypes.Held } = {}
        local audit = options.audit

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): (AdapterTypes.Session?, string?)
            local key = tostring(userId)
            local stored: unknown = nil
            pcall(function()
                stored = store:GetAsync(key)
            end)
            if hooks.cancelled() then
                return nil, nil
            end
            local data = readGameData(stored) or createTemplate()
            local outbox: { [string]: boolean } = {}

            local function write(): boolean
                -- The outbox is saved beside the data, as one more field of the value.
                local snapshot: { [unknown]: unknown } = asTable(deepCopy(data)) or {}
                if next(outbox) ~= nil then
                    snapshot.outbox = table.clone(outbox)
                end
                return (pcall(function()
                    store:SetAsync(key, snapshot)
                end))
            end

            local function save(): AdapterTypes.SaveResult
                local snapshot = readGameData(deepCopy(data))
                local result: AdapterTypes.SaveResult = if write() then "Saved" else "Failed"
                hooks.onSave(result, if result == "Saved" then snapshot else nil, nil)
                return result
            end

            local state: NaiveTypes.Held
            local session: AdapterTypes.Session = {
                read = function(): GameTypes.GameData
                    return data
                end,
                apply = function(name: string, args: GameTypes.OperationArgs): boolean
                    local operation = gameOperations[name]
                    local before = data.coins
                    if operation == nil or not operation(data, args) then
                        return false
                    end
                    if audit ~= nil then
                        audit({ userId = userId, operation = name, coins = data.coins - before })
                    end
                    return true
                end,
                isActive = function(): boolean
                    return state.active
                end,
                save = save,
                release = function(): AdapterTypes.SaveResult
                    state.active = false
                    if byUser[userId] == state then
                        byUser[userId] = nil
                    end
                    return save()
                end,
            }
            state = {
                userId = userId,
                key = key,
                active = true,
                data = data,
                outbox = outbox,
                session = session,
                write = write,
            }
            held[session] = state
            byUser[userId] = state
            server.spawn(function()
                while state.active do
                    server.sleep(SAVE_PERIOD_SECONDS)
                    if state.active then
                        save()
                    end
                end
            end)
            return session, nil
        end

        local function processReceipt(
            session: AdapterTypes.Session,
            purchaseId: string,
            operation: string,
            args: GameTypes.OperationArgs
        ): GameTypes.ReceiptAnswer
            if session.read().purchases[purchaseId] == nil then
                session.apply(operation, args)
            end
            return if session.save() == "Saved" then "PurchaseGranted" else "NotProcessedYet"
        end

        -- Every step in memory, then one write per profile: nothing ties the writes together, and a
        -- step that refuses leaves the earlier ones applied.
        local function transact(steps: { AdapterTypes.Step }): AdapterTypes.TransactOutcome
            for _, step in steps do
                if not step.session.apply(step.operation, step.args) then
                    return "abandoned"
                end
            end
            local written: { [AdapterTypes.Session]: boolean } = {}
            for _, step in steps do
                local state = held[step.session]
                if state ~= nil and not written[step.session] then
                    written[step.session] = true
                    state.write()
                end
            end
            return "done"
        end

        return {
            load = load,
            processReceipt = processReceipt,
            transact = if variant ~= "plain" then transact else nil,
            send = if modules then createNaiveSend(server, STORE, held, byUser) else nil,
        }
    end

    return {
        name = NAMES[variant],
        capabilities = {
            transactions = variant ~= "plain",
            transfers = modules,
            audit = modules,
            erasure = modules,
            refunds = modules,
            switches = modules,
            naming = modules,
            sweep = modules,
        },
        store = STORE,
        keyOf = function(userId: number): string
            return tostring(userId)
        end,
        userOf = function(key: string): number?
            return tonumber(key)
        end,
        locksInKey = false,
        readStored = function(value: unknown): AdapterTypes.StoredProfile
            local fields = asTable(value)
            local inspection = inspectGameData(value)
            local inTransit: { [string]: boolean } = {}
            local outbox: { [unknown]: unknown } = (if fields then asTable(fields.outbox) else nil) or {}
            for id in outbox do
                if type(id) == "string" then
                    inTransit[id] = true
                end
            end
            -- The outbox is the module's own field, not a slice of the game.
            local unknown: { string } = {}
            for _, name in inspection.unknown do
                if name ~= "outbox" then
                    table.insert(unknown, name)
                end
            end
            return {
                data = readGameData(value),
                inTransit = inTransit,
                migrations = inspection.migrations,
                unknown = unknown,
                corrupt = inspection.corrupt,
            }
        end,
        tamper = function(value: unknown, change: (data: { [unknown]: unknown }) -> ()): unknown
            local fields = asTable(value)
            if fields ~= nil then
                change(fields)
            end
            return value
        end,
        world = nil,
        tools = if modules then createNaiveTools(STORE) else {},
        boot = boot,
    }
end

return createNaiveAdapter
