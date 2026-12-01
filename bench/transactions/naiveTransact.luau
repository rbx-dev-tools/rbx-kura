-- The naive transaction every scenario must catch: what a game writes by hand when its library
-- has none. The future value of each slice is worked out at the start, then each record in turn
-- is given its future values and saved, one write per record. No future state beside the
-- current one, no decision, no reservation, and the result is what the coordinator saw of its
-- own saves. It runs on the same core as the module, so only the protocol differs.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferTypes = require("../transfers/TransferTypes")
local createPending = require("../../src/libraries/createPending")
local groupSteps = require("../../src/modules/transactions/groupSteps")

-- The operation that sets a slice to a whole value, by slice.
local ADOPT: { [string]: string } = { coins = "Coins.adopt", bag = "Bag.adopt" }

type Leg = { session: PlayerDataTypes.Session, future: { PlayerDataTypes.NamedStep } }

local started = 0

-- Runs steps on the memory of a session one after the other, as game code does: the core keeps
-- "decided" steps for the plug-in that reserved their slices, and the naive transaction reserves
-- nothing. False at the first step that is refused.
local function run(
    host: PlayerDataTypes.Host,
    session: PlayerDataTypes.Session,
    steps: { PlayerDataTypes.NamedStep }
): boolean
    for _, step in steps do
        if not host.apply(session, step.operation, step.args, nil, "debit").ok then
            return false
        end
    end
    return true
end

local function naiveTransact(core: TransferTypes.Core, steps: { PlayerDataTypes.OperationStep }): TradeTypes.Pending
    local host = core.host
    started += 1
    local control = createPending(`naive{started}`, host.services.tasks.resume, host.services.report.fail)
    local function refuse(reason: PlayerDataTypes.Reason): TradeTypes.Pending
        control.settle("failed", { ok = false, reason = reason })
        return control.pending
    end

    local ids: { [string]: PlayerDataTypes.Id } = {}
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
        local tried = host.steps(session, grouped.steps[record], "trial", nil)
        if not tried.ok then
            return refuse(tried.reason or "Refused")
        end
        -- The future values: the steps are run, what they made is read, and memory is put back,
        -- with no wait in between.
        local before: { PlayerDataTypes.NamedStep } = {}
        local future: { PlayerDataTypes.NamedStep } = {}
        for _, slice in tried.slices do
            table.insert(before, { operation = ADOPT[slice], args = core.read(ids[record], slice) })
        end
        run(host, session, grouped.steps[record])
        for _, slice in tried.slices do
            table.insert(future, { operation = ADOPT[slice], args = core.read(ids[record], slice) })
        end
        run(host, session, before)
        table.insert(legs, { session = session, future = future })
    end

    host.services.tasks.spawn(function()
        for _, leg in legs do
            local saved = false
            if run(host, leg.session, leg.future) then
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
