-- Every check of a transaction run, on what the keys hold at the end and on what was seen on the
-- way. A trade is an item against coins; its coins leg carries the id of the trade on both
-- sides, and each side of a trade is one write of one record, so a trade that is whole shows as
-- "paid by the buyer and received by the seller, once".
--
--   T2     a trade is applied on one side only; its result disagrees with the keys (reported
--          done and not applied, reported failed and applied; the same for what `outcome` says)
--   E2     a side of a trade was applied twice
--   T6     a record still holds a pending transaction, or a decision key is left, at rest
--   P1     a write changed the data of a record its server did not hold (watchOwners)
--   T1, I1 the coins and the unique items across the records, with the transfers on their way
--          (checkCoins and checkItems of the transfer scenarios; a gift lost shows as T3)
--   CHECK  a thread threw; the module counted a conflict or a transaction it cannot apply; the
--          run did not come to rest
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local checkCoins = require("../transfers/checkCoins")
local checkItems = require("../transfers/checkItems")
local collectTransit = require("../transfers/collectTransit")
local readStored = require("../transfers/readStored")
local readTrades = require("./readTrades")
local shaped = require("../transfers/shaped")

local SAMPLE: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }

local function checkTrades(result: TradeTypes.RunResult): TradeTypes.Report
    local violations: { TradeTypes.Violation } = table.clone(result.violations)
    local world = result.world
    local function breach(id: string, rule: string, detail: string)
        table.insert(violations, { id = id, rule = rule, detail = detail })
    end

    for _, failure in world.scheduler.failures do
        breach("CHECK", "a thread threw", `{failure.owner} at {string.format("%.1f", failure.at)}: {failure.message}`)
    end
    for _, name in { "transactions.conflict", "transactions.stuck", "inbox.mismatch" } do
        if (result.counters[name] or 0) > 0 then
            breach("CHECK", "the module reported an error of the game or of its own", `{name}: {result.counters[name]}`)
        end
    end
    if not result.rested then
        breach("CHECK", "the run did not come to rest", "a transaction, a decision key or a held record is left")
    end
    for _, one in result.ownerBreaches do
        breach(
            "P1",
            "a write changed owned data without holding the record",
            `{one.key} at {string.format("%.1f", one.t)}: {one.detail}`
        )
    end

    local stored = readTrades(world, violations)
    local coins: { [string]: TransferGameTypes.Coins } = {}
    for _, one in stored do
        local data = one.record.data.coins
        coins[one.name] = if data ~= nil then shaped(SAMPLE, data) else SAMPLE
        if one.zone.pending ~= nil then
            breach("T6", "a record still holds a pending transaction at rest", `{one.name}: {one.zone.pending.id}`)
        end
    end
    for _, key in world.backend.keys(TradeFormat.DECISION_STORE) do
        breach("T6", "a decision key is left at rest", key)
    end

    local done, failed, unresolved, silent = 0, 0, 0, 0
    local refused: { [string]: number } = {}
    for _, trade in result.trades do
        local seller = coins[`player/u{string.format("%d", trade.seller)}`] or SAMPLE
        local buyer = coins[`player/u{string.format("%d", trade.buyer)}`] or SAMPLE
        local paid, received = buyer.sent[trade.id] or 0, seller.received[trade.id] or 0
        local where = `{trade.id}: paid {paid}, received {received}, price {trade.price}`
        if paid > trade.price or received > trade.price then
            breach("E2", "a side of a trade was applied twice", where)
        elseif paid ~= received then
            breach("T2", "a trade is applied on one side only", where)
        end
        local applied = paid > 0 or received > 0
        local status = trade.pending.status()
        local answer = trade.pending.result()
        if status == "done" then
            done += 1
            if not applied then
                breach("T2", "a trade reported done is not in the keys", where)
            end
        elseif status == "failed" then
            failed += 1
            if answer ~= nil and not answer.ok then
                refused[answer.reason] = (refused[answer.reason] or 0) + 1
            end
            if applied then
                breach("T2", "a trade reported failed is in the keys", where)
            end
        else
            -- Settled as unresolved, or never settled: its coordinator stopped.
            if status == "unresolved" then
                unresolved += 1
            else
                silent += 1
            end
        end
        local late = result.late[trade.id]
        if (late == "applied" and not applied) or (late == "aborted" and applied) then
            breach("T2", "what the records answer about a trade disagrees with the keys", `{where}, answered {late}`)
        end
    end

    -- The coins and the items as a whole, with the gifts of the same run.
    local transfers = readStored(world, {})
    local transit = collectTransit(transfers)
    checkCoins(transfers, transit, violations)
    checkItems(transfers, transit, false, violations)

    return {
        violations = violations,
        trades = #result.trades,
        done = done,
        failed = failed,
        unresolved = unresolved,
        silent = silent,
        refused = refused,
        counters = result.counters,
    }
end

return checkTrades
