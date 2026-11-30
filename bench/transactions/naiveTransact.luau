-- The naive transaction every scenario must catch: what a game writes by hand when its library
-- has none. The future value of each slice is worked out at the start, then each record in turn
-- is given its future values and saved, one write per record. No future state beside the
-- current one, no decision, no reservation, and the result is what the coordinator saw of its
-- own saves. It runs on the same host as the module, so only the protocol differs.
local StandinTypes = require("../standin/StandinTypes")
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local createPending = require("../../src/modules/transactions/createPending")
local groupSteps = require("../../src/modules/transactions/groupSteps")

-- The operation that sets a slice to a whole value, by slice.
local ADOPT: { [string]: string } = { coins = "Coins.adopt", bag = "Bag.adopt" }

type Leg = { session: TransactionTypes.Session, future: { StandinTypes.Step } }

local started = 0

local function naiveTransact(standin: StandinTypes.Standin, steps: { TransactionTypes.Step }): TradeTypes.Pending
    local host = standin.host
    started += 1
    local control = createPending(`naive{started}`, host.services.report.fail)
    local function refuse(reason: string): TradeTypes.Pending
        control.settle("failed", { ok = false, reason = reason })
        return control.pending
    end

    local ids: { [string]: TransactionTypes.Id } = {}
    for _, step in steps do
        ids[host.recordOf(step.id)] = step.id
    end
    local grouped = groupSteps(host.recordOf, steps)
    local legs: { Leg } = {}
    for _, record in grouped.participants do
        local session = host.sessionOf(record)
        if session == nil then
            return refuse("NotLoaded")
        end
        local tried = standin.steps(session, grouped.steps[record], false)
        if not tried.ok then
            return refuse(tried.reason or "Refused")
        end
        -- The future values: the steps are run, what they made is read, and memory is put back,
        -- with no wait in between.
        local before: { StandinTypes.Step } = {}
        local future: { StandinTypes.Step } = {}
        for _, slice in tried.slices do
            table.insert(before, { operation = ADOPT[slice], args = standin.read(ids[record], slice) })
        end
        standin.steps(session, grouped.steps[record], true)
        for _, slice in tried.slices do
            table.insert(future, { operation = ADOPT[slice], args = standin.read(ids[record], slice) })
        end
        standin.steps(session, before, true)
        table.insert(legs, { session = session, future = future })
    end

    host.services.tasks.spawn(function()
        for _, leg in legs do
            local saved = false
            if standin.steps(leg.session, leg.future, true).ok then
                for _ = 1, TradeFormat.NAIVE_SAVE_TRIES do
                    saved = host.save(leg.session) == "Saved"
                    if saved or not host.isHeld(leg.session) then
                        break
                    end
                    host.services.tasks.wait(1)
                end
            end
            if not saved then
                control.settle("failed", { ok = false, reason = "Aborted" })
                return
            end
        end
        control.settle("done", { ok = true, value = nil })
    end)
    return control.pending
end

return naiveTransact
