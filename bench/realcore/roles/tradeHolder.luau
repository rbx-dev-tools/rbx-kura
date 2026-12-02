-- `trade`, played by one role alone: a trade between two keys this server holds, a player record
-- that pays and a world record that is paid, through the transactions module and its built-in
-- decision store (requirement T2, design 11.4). Nothing is injected: on the real service the
-- trade must be done, both keys must hold it, and the coordinator must have removed the decision
-- key it wrote, from a data store the library named and opened by itself.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local SCENARIO = "trade"

local function tradeHolder(stage: CoreRunTypes.Stage)
    local module = stage.trade
    if module == nil then
        error("this role has no transactions module", 0)
    end
    local player, stall = CoreRunFormat.PLAYERS.trade, CoreRunFormat.TRADE_WORLD_ID
    local buyer = stage.load(SCENARIO, player)
    if buyer == nil then
        return
    end
    local seller = stage.load(SCENARIO, stall)
    if seller == nil then
        stage.release(SCENARIO, buyer)
        return
    end
    stage.add(player, CoreRunFormat.TRADE_COINS, stage.role)
    -- Both leases confirmed by a saved write: value is free to move.
    stage.settle(SCENARIO, player)
    stage.settle(SCENARIO, stall)
    stage.snapshot(SCENARIO, "before", player)
    stage.snapshot(SCENARIO, "before", stall)

    local started = stage.elapsed()
    local pending = module.trade(player, stall, CoreRunFormat.TRADE_PRICE)
    local result = pending.awaitAsync()
    stage.emit(SCENARIO, "trade", {
        status = pending.status(),
        reason = if result.ok then nil else result.reason,
        seconds = stage.elapsed() - started,
    })

    -- The coordinator removes the key once it saw both records resolved, right after it reports.
    local removed, waited = false, 0
    while waited <= CoreRunFormat.DECISION_WAIT_SECONDS do
        if module.decision(pending.id) == false then
            removed = true
            break
        end
        stage.wait(1)
        waited += 1
    end
    stage.emit(SCENARIO, "decision", { removed = removed, seconds = waited })

    stage.snapshot(SCENARIO, "after", player)
    stage.snapshot(SCENARIO, "after", stall)
    stage.release(SCENARIO, seller)
    stage.release(SCENARIO, buyer)
end

return tradeHolder
