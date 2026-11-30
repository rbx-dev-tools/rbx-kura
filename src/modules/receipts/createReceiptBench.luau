-- The receipts module on the real core, for its specs: servers of one simulated experience
-- (`testing/createMemoryWorld`), each with an instance of the core, the module, and a wallet that
-- counts how many times each purchase was granted. The data stores answer at once; `hold` makes
-- the writes of one server wait until `resume`, so a spec can act while a save is in flight.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ReceiptTypes = require("./ReceiptTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")
local createReceipts = require("./createReceipts")
local readRecord = require("../../core/record/readRecord")
local watchPlugins = require("../../testing/watchPlugins")

-- The data of the test record: coins, and how many times each purchase was granted.
export type Wallet = { coins: number, grants: { [string]: number } }
export type GrantArgs = { purchaseId: string, coins: number }

export type Server = {
    job: string,
    playerData: PlayerDataTypes.PlayerData,
    receipts: ReceiptTypes.Receipts,
    plugin: PlayerDataTypes.Plugin,
    -- Adds coins and counts the grant of the purchase. Refuses an amount that is not positive.
    grantCoins: PlayerDataTypes.Operation<GrantArgs, number>,
    -- Loads a record, letting time pass until the load answers. True when it is held.
    load: (id: number) -> boolean,
    -- Saves and releases the record this server holds.
    leave: (id: number) -> (),
    -- While true, a write of this server waits after it was asked for, until `resume`.
    hold: (holding: boolean) -> (),
    -- Lets the oldest held write go.
    resume: () -> (),
    wallet: (id: number) -> Wallet?,
    -- Saves of this server that ended, whatever they answered.
    saves: () -> number,
}

export type Bench = {
    world: TestingTypes.MemoryWorld,
    server: (job: string, config: ReceiptTypes.Config?) -> Server,
    -- What the key of a player holds: the wallet and the receipts zone, nil when absent.
    stored: (id: number) -> (Wallet?, unknown),
    -- The key name of a player, for `world.failNext`.
    keyOf: (id: number) -> string,
}

local LOAD_SECONDS = 120

local function readWallet(value: unknown): Wallet?
    local fields = asTable(value)
    local coins, grants = fields and fields.coins, fields and asTable(fields.grants)
    if type(coins) ~= "number" or grants == nil then
        return nil
    end
    local counted: { [string]: number } = {}
    for purchaseId, times in grants do
        if type(purchaseId) == "string" and type(times) == "number" then
            counted[purchaseId] = times
        end
    end
    return { coins = coins, grants = counted }
end

local function createReceiptBench(): Bench
    local world = createMemoryWorld()
    local naming: PlayerDataTypes.PlayerData? = nil

    local function createServer(job: string, config: ReceiptTypes.Config?): Server
        local services = world.server(job)
        local parked: { thread } = {}
        local holding = false
        local saves = 0
        local inner = services.dataStores.get
        services.dataStores.get = function(name: string): ServiceTypes.DataStore
            local store = inner(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    if holding then
                        table.insert(parked, coroutine.running())
                        coroutine.yield()
                    end
                    return store:UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
            }
        end

        local playerData, plugins = watchPlugins(createPlayerData(services, {
            game = "spec",
            dataVersion = 1,
            environment = "test",
        }))
        naming = naming or playerData
        local empty: Wallet = { coins = 0, grants = {} }
        local wallet = playerData.slice({
            key = "wallet",
            default = empty,
            totals = {
                coins = function(data: Wallet): number
                    return data.coins
                end,
            },
        })
        local grantCoins = playerData.operation({
            name = "Shop.grantCoins",
            slice = wallet,
            run = function(data: Wallet, args: GrantArgs): (Wallet?, number)
                if args.coins <= 0 then
                    return nil, data.coins
                end
                local grants = table.clone(data.grants)
                grants[args.purchaseId] = (grants[args.purchaseId] or 0) + 1
                return { coins = data.coins + args.coins, grants = grants }, data.coins + args.coins
            end,
        })
        local receipts = createReceipts(playerData, config)
        playerData.signals.saved.connect(function()
            saves += 1
        end)
        local handles: { [number]: PlayerDataTypes.Session } = {}

        return {
            job = job,
            playerData = playerData,
            receipts = receipts,
            plugin = plugins[1],
            grantCoins = grantCoins,
            load = function(id: number): boolean
                local answer: { result: PlayerDataTypes.Result<PlayerDataTypes.Session>? } = {}
                services.tasks.spawn(function()
                    answer.result = playerData.loadAsync(id)
                end)
                local waited = 0
                while answer.result == nil and waited < LOAD_SECONDS do
                    world.advance(1)
                    waited += 1
                end
                local result = answer.result
                if result ~= nil and result.ok then
                    handles[id] = result.value
                    return true
                end
                return false
            end,
            leave = function(id: number)
                local handle = handles[id]
                handles[id] = nil
                if handle ~= nil then
                    services.tasks.spawn(function()
                        playerData.releaseAsync(handle)
                    end)
                end
            end,
            hold = function(value: boolean)
                holding = value
            end,
            resume = function()
                local thread = table.remove(parked, 1)
                if thread ~= nil then
                    local ok, problem = coroutine.resume(thread)
                    if not ok then
                        error(debug.traceback(thread, tostring(problem)), 0)
                    end
                end
            end,
            wallet = function(id: number): Wallet?
                return playerData.read(id, wallet)
            end,
            saves = function(): number
                return saves
            end,
        }
    end

    local function nameOf(id: number): { store: string, key: string }
        if naming == nil then
            error("make a server before reading a key", 0)
        end
        return naming.nameOf(id)
    end

    return {
        world = world,
        server = createServer,
        stored = function(id: number): (Wallet?, unknown)
            local name = nameOf(id)
            local record = readRecord(world.stored(name.store, name.key))
            if record == nil then
                return nil, nil
            end
            return readWallet(record.data.wallet), record.zones.receipts
        end,
        keyOf = function(id: number): string
            return nameOf(id).key
        end,
    }
end

return createReceiptBench
