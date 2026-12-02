-- The tools of the adapter of the core in the session mode: what support, a webhook or an operator
-- runs from a machine that is not a game server, each through the public API of an instance started
-- there with the build's slice and operations (`start`). Each yields and answers whether it did
-- what was asked.
--
--   erase     `eraseAsync` (X5): refused with `Held` while a server holds the record.
--   refund    `orders.refund` (T6) with the game's `refundPurchase`, the id `refund/<purchase>`.
--   order     `orders.apply` of the game's `giftCredit` (a credit `order/<id>`), `orders.hold` or
--             `orders.lift` (T3, X4), from this instance or through the order tool over Open
--             Cloud on the simulated service (`createSimCloud`). A call that failed is sent again
--             with the same order id, so a write that landed answers `Duplicate`, which counts.
--   restore   `restoreAsync` (X2), at a time the stage picked among the versions of the key.
--   repair    `readQuarantineAsync`, the coins of the copy made to add up from the profile's own
--             records, then `repairCorruptAsync` (I4).
--   sweep     the orphan transactions (`sweepCore`), and `rollOut` the switches of a two-step
--             deployment (`rollOutCore`).
local AdapterTypes = require("./AdapterTypes")
local CloudOrderTypes = require("../../tools/orders/CloudOrderTypes")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local GameFormat = require("../game/GameFormat")
local GameTypes = require("../game/GameTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local WorldTypes = require("../sim/WorldTypes")
local buildOrder = require("../../src/modules/orders/buildOrder")
local cloudStamp = require("../../tools/orders/cloudStamp")
local createBuild = require("../game/createBuild")
local createOrders = require("../../src/modules/orders/createOrders")
local createSimCloud = require("./createSimCloud")
local deepCopy = require("../../src/libraries/deepCopy")
local fixCoins = require("./fixCoins")
local nameRecord = require("../../src/core/naming/nameRecord")
local rollOutCore = require("./rollOutCore")
local sendCloudOrder = require("../../tools/orders/sendCloudOrder")
local sweepCore = require("./sweepCore")
local tamperCoreRecord = require("./tamperCoreRecord")

-- Tries of a placement that failed, and the seconds between them.
local PLACE_TRIES = 4
local PLACE_RETRY_SECONDS = 3
-- What the order tool sends as its key and its universe: made up, the simulated service checks
-- neither.
local CLOUD_KEY = "bench-key"
local CLOUD_UNIVERSE = "1234567890"

local function createCoreTools(naming: NamingTypes.Context, start: CoreAdapterTypes.Start): AdapterTypes.Tools
    local function instance(server: WorldTypes.Server, build: GameTypes.Build?)
        local _, playerData, _, operations = start(server, { build = build or createBuild() })
        return playerData, operations
    end

    -- Places one order, again with the same id after a failure that may have landed.
    local function placed(server: WorldTypes.Server, place: () -> PlayerDataTypes.Result<nil>): boolean
        for try = 1, PLACE_TRIES do
            local result = place()
            if result.ok or result.reason == "Duplicate" then
                return true
            elseif result.reason ~= "SaveFailed" or try == PLACE_TRIES then
                return false
            end
            server.sleep(PLACE_RETRY_SECONDS)
        end
        return false
    end

    -- The order as the tool over Open Cloud sends it: by the name of its operation.
    local function cloudRequest(order: AdapterTypes.ToolOrder): OrdersTypes.OrderRequest
        if order.kind == "grant" then
            return {
                kind = "apply",
                by = "support",
                operation = "giftCredit",
                args = { id = GameFormat.ORDER_PREFIX .. order.id, amount = order.amount },
            }
        end
        return { kind = order.kind, by = "support" }
    end

    return {
        erase = function(server: WorldTypes.Server, userId: number): boolean
            local playerData = instance(server, nil)
            return playerData.eraseAsync(userId).ok
        end,
        refund = function(server: WorldTypes.Server, userId: number, purchaseId: string): boolean
            local playerData, operations = instance(server, nil)
            local orders = createOrders(playerData)
            local args: GameTypes.OperationArgs = { id = purchaseId }
            return placed(server, function(): PlayerDataTypes.Result<nil>
                return orders.refund(userId, purchaseId, operations.refundPurchase, args, { by = "refunds" })
            end)
        end,
        order = function(
            server: WorldTypes.Server,
            userId: number,
            order: AdapterTypes.ToolOrder,
            build: GameTypes.Build
        ): boolean
            if order.via == "cloud" then
                local name = nameRecord(naming, userId, false)
                local call: CloudOrderTypes.CloudCall = {
                    transport = createSimCloud(server),
                    apiKey = CLOUD_KEY,
                    target = { universeId = CLOUD_UNIVERSE, store = name.store, key = name.key },
                    written = cloudStamp(server.clock.time()),
                }
                local stored = buildOrder(cloudRequest(order), nil, 1)
                return placed(server, function(): PlayerDataTypes.Result<nil>
                    return sendCloudOrder(call, order.id, stored)
                end)
            end
            local playerData, operations = instance(server, build)
            local orders = createOrders(playerData)
            local from: OrdersTypes.Sender = { by = "support", note = order.kind }
            local args: GameTypes.OperationArgs = { id = GameFormat.ORDER_PREFIX .. order.id, amount = order.amount }
            return placed(server, function(): PlayerDataTypes.Result<nil>
                if order.kind == "hold" then
                    return orders.hold(userId, order.id, from)
                elseif order.kind == "lift" then
                    return orders.lift(userId, order.id, from)
                end
                return orders.apply(userId, order.id, operations.giftCredit, args, from)
            end)
        end,
        restore = function(server: WorldTypes.Server, userId: number, atMs: number, build: GameTypes.Build): boolean
            local playerData = instance(server, build)
            return playerData.restoreAsync(userId, atMs).ok
        end,
        repair = function(server: WorldTypes.Server, userId: number, build: GameTypes.Build): boolean
            local playerData = instance(server, build)
            local read = playerData.readQuarantineAsync(userId)
            if not read.ok or read.value == nil then
                return false
            end
            local fixed = tamperCoreRecord(deepCopy(read.value.raw), fixCoins)
            return playerData.repairCorruptAsync(userId, fixed).ok
        end,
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
    }
end

return createCoreTools
