-- Builds the transactions module on the host of an instance of the core (design 11.1, 11.4):
-- registers its plug-in and returns its API. A game calls `createTransactions`, which passes the
-- host of its instance; specs and the bench pass a host with members replaced.
--
--   local transactions = registerTransactions(hostOf(store))
--   local trade = transactions.transact({
--       transactions.step(sellerId, giveSword, { id = swordId }),
--       transactions.step(buyerId, receiveSword, { id = swordId }),
--       transactions.step(buyerId, payCoins, { id = tradeId, amount = 50 }),
--       transactions.step(sellerId, receiveCoins, { id = tradeId, amount = 50 }),
--   })
--   trade.settled(function(result) end)
--
-- In version 1 every participant is a record this server holds (requirement T2). What must cross
-- servers goes through the inbox.
--
-- The module refuses a core that does not ask `changeBlocked`: without the refusal of every
-- change of a reserved slice, ordinary game code can make a committed step refuse, which leaves
-- one side of a trade applied alone and its record unable to load.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local createDecisionStore = require("./createDecisionStore")
local listTrades = require("./listTrades")
local mergeTransaction = require("./mergeTransaction")
local outcomeOf = require("./outcomeOf")
local reserves = require("./reserves")
local resolveLimits = require("./resolveLimits")
local resolveLoad = require("./resolveLoad")
local settleSave = require("./settleSave")
local startTransaction = require("./startTransaction")

local function registerTransactions(
    host: Kura.Host,
    config: TransactionTypes.Config?,
    others: { Kura.Host }?
): (TransactionTypes.Transactions, TransactionTypes.State)
    local given: TransactionTypes.Config = config or {}
    -- Checked before anything is registered: a refused config leaves the instance as it was.
    local limits = resolveLimits(given)
    -- The group (design 36.2): the first instance, then the others in the order given. The
    -- records of the first are named as participants by their record names, those of any other
    -- by "<storeName>:<record>", so two of them may not share a store name.
    local hosts: { Kura.Host } = { host }
    local prefixes: { string } = { "" }
    local listed: { Kura.Host } = others or {}
    for _, other in listed do
        for index, seen in hosts do
            if seen == other or (index > 1 and seen.instanceName == other.instanceName) then
                error(`transactions: the instance "{other.instanceName}" is named twice in one group`, 0)
            end
        end
        table.insert(hosts, other)
        table.insert(prefixes, other.instanceName .. TransactionFormat.MEMBER_SEPARATOR)
    end
    for _, each in hosts do
        for _, hook in TransactionFormat.REQUIRED_HOOKS do
            if not each.supports(hook) then
                error(
                    `transactions: this core does not call "{hook}" of a plug-in, which the module cannot do without`,
                    0
                )
            end
        end
    end
    -- The decision store the game gave, or the built-in one of the first instance, named by its
    -- naming function: one store for the whole group.
    local decisions: TransactionTypes.DecisionStore
    local decisionStore: string? = nil
    local supplied = given.decisions
    if supplied ~= nil then
        decisions = supplied
    else
        decisions, decisionStore = createDecisionStore(host, given.storeName)
    end
    -- The plug-ins and the state name each other: the hooks read the state, and the state keeps
    -- the members, which is how the core knows whose decided steps it is asked to run.
    local state: TransactionTypes.State
    -- The plug-in of one member, which it reaches through `memberOf`: a member and its plug-in name
    -- each other.
    local function pluginOf(memberOf: () -> TransactionTypes.Member): Kura.Plugin
        return {
            name = TransactionFormat.PLUGIN_NAME,
            zones = { TransactionFormat.ZONE },
            merge = function(_: string, stored: unknown, memory: unknown, _: Kura.SaveContext): unknown
                return mergeTransaction(stored, memory, state.limits.outcomesKept)
            end,
            afterSave = function(
                session: Kura.Session,
                outcome: Kura.SaveOutcome,
                seen: { [string]: unknown },
                save: Kura.SaveContext
            )
                settleSave(state, memberOf(), session, outcome, seen, save)
            end,
            resolveOnLoad = function(session: Kura.Session, seen: { [string]: unknown }): boolean
                return resolveLoad(state, memberOf(), session, seen)
            end,
            changeBlocked = function(session: Kura.Session, slice: string): Kura.BlockReason?
                -- The slices a transaction touches are reserved until its steps are in memory or
                -- it is aborted (`reserves`): nothing else changes them meanwhile. Value cannot
                -- leave a slice nothing may change, so the module needs no `moveBlocked`. The
                -- record as a whole stays open: its other slices keep working.
                local hold = state.holds[session.sessionId]
                return if hold ~= nil and hold.member == memberOf() and reserves(hold, slice) then "Busy" else nil
            end,
            beforeClose = function()
                -- The transactions in flight of the whole group get a moment to decide. One that
                -- does not is left as its keys hold it: a release drops a pending state only for
                -- the outcome this server decided, and the next owner resolves the rest.
                local tasks = memberOf().host.services.tasks
                local waited = 0
                while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do
                    waited += tasks.wait(TransactionFormat.CLOSE_POLL_SECONDS)
                end
            end,
        }
    end
    local members: { TransactionTypes.Member } = {}
    for index, each in hosts do
        local member: TransactionTypes.Member
        local plugin = pluginOf(function(): TransactionTypes.Member
            return member
        end)
        member = { host = each, plugin = plugin, prefix = prefixes[index] }
        table.insert(members, member)
    end
    state = {
        host = host,
        plugin = members[1].plugin,
        members = members,
        decisions = decisions,
        decisionStore = decisionStore,
        raise = host.services.report.fail,
        limits = limits,
        holds = {},
        active = 0,
    }

    for _, member in members do
        member.host.register(member.plugin)
        member.host.ended(function(session: Kura.Session)
            -- The reservation ends with the session. The key keeps what it holds.
            local hold = state.holds[session.sessionId]
            if hold ~= nil and hold.member == member then
                state.holds[session.sessionId] = nil
            end
        end)
    end

    local transactions: TransactionTypes.Transactions = {
        step = function<A, R, T>(id: Kura.Id, operation: Kura.Operation<A, R, T>, args: A): Kura.OperationStep
            return { kind = "operation", id = id, operation = operation.name, args = args }
        end,
        transact = function(steps: { Kura.OperationStep }): Kura.Pending<nil>
            return startTransaction(state, steps)
        end,
        outcomeAsync = function(id: string, ids: { Kura.Id }): TransactionTypes.Outcome?
            return outcomeOf(state, id, ids)
        end,
        listAsync = function(id: Kura.Id): Kura.Result<TransactionTypes.TradesView>
            local badTarget = host.checkTarget(id)
            if badTarget ~= nil then
                return { ok = false, reason = "Invalid", detail = badTarget }
            end
            local where = host.locate(host.recordOf(id))
            if where == nil then
                return { ok = false, reason = "Invalid", detail = "the id names no record" }
            end
            return listTrades(host.services, where)
        end,
        busy = function(id: Kura.Id, slice: string?): boolean
            for _, member in members do
                local memberHost = member.host
                local session = memberHost.sessionOf(memberHost.recordOf(id))
                local hold = if session ~= nil then state.holds[session.sessionId] else nil
                if hold ~= nil and hold.member == member and reserves(hold, slice) then
                    return true
                end
            end
            return false
        end,
    }
    -- The state is returned for specs.
    return transactions, state
end

return registerTransactions
