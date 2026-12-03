-- The naive transaction every scenario must catch: what a game writes by hand when its library
-- has none. The future value of each slice is worked out at the start, then each record in turn
-- is given its future values and saved, one write per record. No future state beside the
-- current one, no decision, no reservation, and the result is what the coordinator saw of its
-- own saves. It runs on the same core as the module, so only the protocol differs.
local KuraTypes = require("../../src/KuraTypes")
local TradeFormat = require("./TradeFormat")
local TradeTypes = require("./TradeTypes")
local TransferTypes = require("../transfers/TransferTypes")
local createPending = require("../../src/libraries/createPending")

-- The operation that sets a slice to a whole value, by slice.
local ADOPT: { [string]: string } = {
    coins = "Coins.adopt",
    bag = "Bag.adopt",
    realm = "Realm.adopt",
    vouchers = "Voucher.adopt",
    boosts = "Boost.adopt",
}

type Leg = { core: TransferTypes.Core, session: KuraTypes.Session, future: { KuraTypes.NamedStep } }

local started = 0

-- Runs steps on the memory of a session one after the other, as game code does: the core keeps
-- "decided" steps for the plug-in that reserved their slices, and the naive transaction reserves
-- nothing. False at the first step that is refused.
local function run(host: KuraTypes.Host, session: KuraTypes.Session, steps: { KuraTypes.NamedStep }): boolean
    for _, step in steps do
        if not host.apply(session, step.operation, step.args, nil, "debit").ok then
            return false
        end
    end
    return true
end

-- The instance of the server that holds the record of `id`: the first core that holds it.
local function holderOf(cores: { TransferTypes.Core }, id: KuraTypes.Id): (TransferTypes.Core?, string)
    for _, core in cores do
        local record = core.host.recordOf(id)
        if core.host.sessionOf(record) ~= nil then
            return core, record
        end
    end
    return nil, cores[1].host.recordOf(id)
end

local function naiveTransact(cores: { TransferTypes.Core }, steps: { KuraTypes.OperationStep }): TradeTypes.Pending
    local services = cores[1].host.services
    started += 1
    local control = createPending(`naive{started}`, services.tasks.resume, services.report.fail)
    local function refuse(reason: KuraTypes.Reason): TradeTypes.Pending
        control.settle("failed", { ok = false, reason = reason })
        return control.pending
    end

    -- The steps by record, each record on the instance that holds it.
    local order: { string } = {}
    local byRecord: { [string]: { core: TransferTypes.Core, id: KuraTypes.Id, steps: { KuraTypes.NamedStep } } } = {}
    for _, step in steps do
        local core, record = holderOf(cores, step.id)
        if core == nil then
            return refuse("NotLoaded")
        end
        local entry = byRecord[record]
        if entry == nil then
            entry = { core = core, id = step.id, steps = {} }
            byRecord[record] = entry
            table.insert(order, record)
        end
        table.insert(entry.steps, { operation = step.operation, args = step.args })
    end
    table.sort(order)
    local legs: { Leg } = {}
    for _, record in order do
        local entry = byRecord[record]
        local core, host = entry.core, entry.core.host
        local session = host.sessionOf(record)
        if session == nil then
            return refuse("NotLoaded")
        end
        local tried = host.steps(session, entry.steps, "trial", nil)
        if not tried.ok then
            return refuse(tried.reason or "Refused")
        end
        -- The future values: the steps are run, what they made is read, and memory is put back,
        -- with no wait in between.
        local before: { KuraTypes.NamedStep } = {}
        local future: { KuraTypes.NamedStep } = {}
        for _, slice in tried.slices do
            table.insert(before, { operation = ADOPT[slice], args = core.read(entry.id, slice) })
        end
        run(host, session, entry.steps)
        for _, slice in tried.slices do
            table.insert(future, { operation = ADOPT[slice], args = core.read(entry.id, slice) })
        end
        run(host, session, before)
        table.insert(legs, { core = core, session = session, future = future })
    end

    services.tasks.spawn(function()
        for _, leg in legs do
            local host = leg.core.host
            local saved = false
            if run(host, leg.session, leg.future) then
                for _ = 1, TradeFormat.NAIVE_SAVE_TRIES do
                    saved = host.saveAsync(leg.session) == "Saved"
                    if saved or not host.isHeld(leg.session) then
                        break
                    end
                    services.tasks.wait(1)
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
