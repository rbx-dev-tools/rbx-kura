-- ProfileStore 1.0.3 as patched by Scribe, behind the adapter interface. The library file is the
-- unmodified one of `bench/reference/profilestore`, loaded once per simulated server.
--
-- It is used as its documentation says a game should use it: `StartSessionAsync` with `Cancel` for
-- a player who left, `EndSession` on leave, `IsActive` before value leaves a profile. Receipts
-- follow the documented pattern (the purchase id is kept in the profile and the answer is
-- PurchaseGranted only once a save holds it), with `SaveAwait`, which the Scribe patch adds so the
-- game knows what its own save did. The library drives its own shutdown through BindToClose.
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local createTemplate = require("../game/createTemplate")
local deepCopy = require("../../src/libraries/deepCopy")
local fs = require("@lune/fs")
local gameOperations = require("../game/gameOperations")
local inspectGameData = require("../game/inspectGameData")
local luau = require("@lune/luau")
local readGameData = require("../game/readGameData")

export type Options = {
    -- `AUTO_SAVE_PERIOD`, 300 seconds in the library.
    autoSavePeriod: number?,
}

local SOURCE_PATH = "bench/reference/profilestore/ProfileStore.luau"
local STORE = "PlayerData"

local function toResult(settled: unknown): AdapterTypes.SaveResult
    if settled == "Saved" then
        return "Saved"
    elseif settled == "NotOwned" then
        return "NotOwned"
    end
    return "Failed"
end

local function readStored(value: unknown): AdapterTypes.StoredProfile
    local record = asTable(value)
    if record == nil then
        return {}
    end
    local meta = asTable(record.MetaData)
    local active = if meta then asTable(meta.ActiveSession) else nil
    local holder = if active then active[2] else nil
    local epoch = if meta then meta.SessionLoadCount else nil
    local inspection = inspectGameData(record.Data)
    return {
        data = readGameData(record.Data),
        holder = if typeof(holder) == "string" then holder else nil,
        epoch = if typeof(epoch) == "number" then epoch else nil,
        migrations = inspection.migrations,
        unknown = inspection.unknown,
        corrupt = inspection.corrupt,
    }
end

-- The file is read here, outside any simulated thread: Lune's file functions yield to Lune's own
-- scheduler, which a simulated thread must never do. Run the bench from the repository root.
local function createProfileStoreAdapter(options: Options?): AdapterTypes.Adapter
    local bytecode = luau.compile(fs.readFile(SOURCE_PATH))
    local autoSavePeriod = if options then options.autoSavePeriod else nil

    -- The library is untyped third-party code: the module, its store and its profiles are `any`,
    -- and what comes out of them is narrowed before the bench uses it.
    local function start(server: WorldTypes.Server): any
        local ProfileStore: any = server.loadModule(bytecode, "ProfileStore")
        if autoSavePeriod ~= nil then
            ProfileStore.SetConstant("AUTO_SAVE_PERIOD", autoSavePeriod)
        end
        return ProfileStore.New(STORE, createTemplate())
    end

    -- The library has no validation, no migration, no transfer and no audit: the build is the
    -- game's business, and the test game does those by hand.
    local function boot(server: WorldTypes.Server, _: AdapterTypes.BootOptions): AdapterTypes.Library
        local store: any = start(server)
        local profiles: { [AdapterTypes.Session]: any } = {}

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): (AdapterTypes.Session?, string?)
            local profile: any = store:StartSessionAsync(tostring(userId), { Cancel = hooks.cancelled })
            if profile == nil then
                return nil, nil
            end
            local releasing = false
            local lastContext: unknown, endingContext: unknown = nil, nil
            local releaseResult: AdapterTypes.SaveResult? = nil
            local waiting: thread? = nil

            profile.OnSave:Connect(function(context: unknown)
                lastContext = context
            end)
            profile.OnLastSave:Connect(function()
                endingContext = lastContext
            end)
            profile.OnSettled:Connect(function(context: unknown, settled: unknown)
                local ending = context == endingContext
                local result: AdapterTypes.SaveResult = toResult(settled)
                -- The patched library answers "NotOwned" for its own final save: once that save has
                -- cleared the lock, the check it runs on the answer no longer finds this session in
                -- the key. So the outcome of a release cannot be told from a lost session, and the
                -- adapter reports it as unknown instead of repeating a "NotOwned" that may be false.
                if ending and result == "NotOwned" then
                    result = "Unknown"
                end
                local saved = if result == "Saved" then readGameData(deepCopy(profile.LastSavedData)) else nil
                hooks.onSave(result, saved, nil)
                if ending then
                    releaseResult = result
                    local resumed = waiting
                    if resumed ~= nil then
                        waiting = nil
                        local ok, problem = coroutine.resume(resumed)
                        if not ok then
                            error(problem, 0)
                        end
                    end
                end
            end)
            profile.OnSessionEnd:Connect(function()
                if not releasing then
                    hooks.onSessionLost()
                end
            end)

            local session: AdapterTypes.Session = {
                read = function(): GameTypes.GameData
                    return profile.Data
                end,
                -- The profile's data is a plain table the game changes in place.
                apply = function(name: string, args: GameTypes.OperationArgs): boolean
                    local operation = gameOperations[name]
                    return operation ~= nil and operation(profile.Data, args)
                end,
                isActive = function(): boolean
                    return profile:IsActive() == true
                end,
                save = function(): AdapterTypes.SaveResult
                    return toResult((profile:SaveAwait()))
                end,
                release = function(): AdapterTypes.SaveResult
                    releasing = true
                    if profile:IsActive() ~= true then
                        return "NotOwned"
                    end
                    profile:EndSession()
                    -- Woken by the handler of OnSettled in the same instant the library settles the
                    -- final save, so the result is known before anything else can happen.
                    if releaseResult == nil then
                        waiting = coroutine.running()
                        coroutine.yield()
                    end
                    return releaseResult or "Unknown"
                end,
            }
            profiles[session] = profile
            return session, nil
        end

        local function processReceipt(
            session: AdapterTypes.Session,
            purchaseId: string,
            operation: string,
            args: GameTypes.OperationArgs
        ): GameTypes.ReceiptAnswer
            local profile: any = profiles[session]
            if profile == nil or profile:IsActive() ~= true then
                return "NotProcessedYet"
            end
            if session.read().purchases[purchaseId] == nil then
                session.apply(operation, args)
            end
            local saved = readGameData(profile.LastSavedData)
            if saved ~= nil and saved.purchases[purchaseId] ~= nil then
                return "PurchaseGranted"
            end
            return if toResult((profile:SaveAwait())) == "Saved" then "PurchaseGranted" else "NotProcessedYet"
        end

        return { load = load, processReceipt = processReceipt }
    end

    return {
        name = if autoSavePeriod then `ProfileStore (auto-save {autoSavePeriod} s)` else "ProfileStore",
        capabilities = { erasure = true },
        store = STORE,
        keyOf = function(userId: number): string
            return tostring(userId)
        end,
        userOf = function(key: string): number?
            return tonumber(key)
        end,
        locksInKey = true,
        readStored = readStored,
        tamper = function(value: unknown, change: (data: { [unknown]: unknown }) -> ()): unknown
            local record = asTable(value)
            local data = if record then asTable(record.Data) else nil
            if data ~= nil then
                change(data)
            end
            return value
        end,
        world = nil,
        tools = {
            -- `ProfileStore:RemoveAsync`, which the library documents for erasure requests.
            erase = function(server: WorldTypes.Server, userId: number): boolean
                local store: any = start(server)
                return store:RemoveAsync(tostring(userId)) == true
            end,
        },
        boot = boot,
    }
end

return createProfileStoreAdapter
