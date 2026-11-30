-- A deliberately broken save module, much like a hand-rolled one: it reads with GetAsync, saves the
-- whole profile with SetAsync every 30 seconds and on leave, keeps no lock, and starts from the
-- template when the read fails. It exists to prove that the invariant checker bites: it must
-- violate P1, T1 and E5. Its "transaction" is two writes one after the other.
local AdapterTypes = require("./AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTemplate = require("../game/createTemplate")
local deepCopy = require("../fakes/deepCopy")
local readGameData = require("../game/readGameData")

local STORE = "NaiveData"
local SAVE_PERIOD_SECONDS = 30

type Held = { key: string, active: boolean }

-- With `transactions`, its gifts go through its own two-write "transaction", so the scenarios
-- written for a transaction across keys can be tried on something that fails them.
local function createNaiveAdapter(transactions: boolean?): AdapterTypes.Adapter
    local function boot(server: WorldTypes.Server): AdapterTypes.Library
        local store: DataStoreTypes.DataStore = server.getDataStore(STORE)
        local held: { [AdapterTypes.Session]: Held } = {}

        local function write(key: string, data: GameTypes.GameData): boolean
            local snapshot = deepCopy(data)
            return (pcall(function()
                store:SetAsync(key, snapshot)
            end))
        end

        local function load(userId: number, hooks: AdapterTypes.SessionHooks): AdapterTypes.Session?
            local key = tostring(userId)
            local stored: unknown = nil
            pcall(function()
                stored = store:GetAsync(key)
            end)
            if hooks.cancelled() then
                return nil
            end
            local data = readGameData(stored) or createTemplate()
            local state: Held = { key = key, active = true }

            local function save(): AdapterTypes.SaveResult
                local snapshot = readGameData(deepCopy(data))
                local result: AdapterTypes.SaveResult = if write(key, data) then "Saved" else "Failed"
                hooks.onSave(result, if result == "Saved" then snapshot else nil, nil)
                return result
            end

            local session: AdapterTypes.Session = {
                data = data,
                isActive = function(): boolean
                    return state.active
                end,
                save = save,
                release = function(): AdapterTypes.SaveResult
                    state.active = false
                    return save()
                end,
            }
            held[session] = state
            server.spawn(function()
                while state.active do
                    server.sleep(SAVE_PERIOD_SECONDS)
                    if state.active then
                        save()
                    end
                end
            end)
            return session
        end

        local function processReceipt(
            session: AdapterTypes.Session,
            purchaseId: string,
            grant: (data: GameTypes.GameData) -> ()
        ): GameTypes.ReceiptAnswer
            if session.data.purchases[purchaseId] == nil then
                grant(session.data)
            end
            return if session.save() == "Saved" then "PurchaseGranted" else "NotProcessedYet"
        end

        local function transact(changes: { AdapterTypes.Change }): boolean
            for _, change in changes do
                change.apply(change.session.data)
            end
            for _, change in changes do
                local state = held[change.session]
                if state then
                    write(state.key, change.session.data)
                end
            end
            return true
        end

        return { load = load, processReceipt = processReceipt, transact = if transactions then transact else nil }
    end

    return {
        name = if transactions then "Naive with transactions" else "Naive",
        hasTransactions = transactions == true,
        store = STORE,
        keyOf = function(userId: number): string
            return tostring(userId)
        end,
        userOf = function(key: string): number?
            return tonumber(key)
        end,
        locksInKey = false,
        readStored = function(value: unknown): AdapterTypes.StoredProfile
            return { data = readGameData(value) }
        end,
        boot = boot,
    }
end

return createNaiveAdapter
