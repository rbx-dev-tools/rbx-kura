-- Every check of a transfer run, on what the keys hold at the end and on what was seen on the way.
--
--   T1, T3, I1, E2, A6   see checkCoins, checkItems, checkMail, checkPendings
--   T3                   a quota was passed in a committed write; an entry is still on its way
--                        once every record was loaded and released again
--   CHECK                a thread threw (a credit that does not match its debit raises here); the
--                        run did not come to rest; a record is still held at the end
local TransferTypes = require("./TransferTypes")
local checkCoins = require("./checkCoins")
local checkItems = require("./checkItems")
local checkMail = require("./checkMail")
local checkPendings = require("./checkPendings")
local collectTransit = require("./collectTransit")
local readStored = require("./readStored")

local function checkTransfers(result: TransferTypes.RunResult): TransferTypes.Report
    local violations: { TransferTypes.Violation } = {}
    local stored = readStored(result.world, violations)
    local transit = collectTransit(stored)

    for _, failure in result.world.scheduler.failures do
        table.insert(violations, {
            id = "CHECK",
            rule = "a thread threw",
            detail = `{failure.owner} at {string.format("%.1f", failure.at)}: {failure.message}`,
        })
    end
    for _, breach in result.quotaBreaches do
        table.insert(violations, {
            id = "T3",
            rule = "a quota was passed in a committed write",
            detail = `{breach.key} at {string.format("%.1f", breach.t)}: {breach.detail}`,
        })
    end
    for _, name in { "inbox.mismatch", "drops.moved" } do
        if (result.counters[name] or 0) > 0 then
            table.insert(violations, {
                id = "CHECK",
                rule = "the module reported an error of the game or of its own",
                detail = `{name}: {result.counters[name]}`,
            })
        end
    end
    if not result.rested then
        table.insert(violations, {
            id = "CHECK",
            rule = "the run did not come to rest",
            detail = "entries are still on their way, or records still held, after every record was loaded again",
        })
    end
    checkCoins(stored, transit, violations)
    checkItems(stored, transit, result.rested, violations)
    checkMail(stored, transit, violations)
    checkPendings(result.started, stored, violations)

    local onWay, parked = 0, 0
    for id, moving in transit do
        if moving.where == "parked" then
            parked += 1
        else
            onWay += 1
            if result.rested then
                table.insert(violations, {
                    id = "T3",
                    rule = "an entry is still on its way at rest",
                    detail = `{id}, in an {moving.where}`,
                })
            end
        end
    end
    local transfers, delivered = 0, 0
    local refused: { [string]: number } = {}
    for _, pending in result.started do
        local status = pending.status()
        local answer = pending.result()
        if status == "failed" and answer ~= nil and not answer.ok then
            refused[answer.reason] = (refused[answer.reason] or 0) + 1
        elseif status ~= "failed" then
            transfers += 1
        end
        if status == "done" then
            delivered += 1
        end
    end
    return {
        violations = violations,
        transfers = transfers,
        delivered = delivered,
        inTransit = onWay,
        parked = parked,
        records = #stored,
        refused = refused,
        counters = result.counters,
    }
end

return checkTransfers
