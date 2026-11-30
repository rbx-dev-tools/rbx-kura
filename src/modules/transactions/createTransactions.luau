-- Builds the transactions module on an instance of the core (design 11.1, 11.4): registers its
-- plug-in and returns its API. A game without trades never calls this, and its records carry no
-- zone `tx`.
--
--   local transactions = createTransactions(host, { decisions = decisionStore })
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
local PlayerDataTypes = require("../../PlayerDataTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local mergeTransaction = require("./mergeTransaction")
local outcomeOf = require("./outcomeOf")
local resolveLoad = require("./resolveLoad")
local settleSave = require("./settleSave")
local startTransaction = require("./startTransaction")

local function createTransactions(
    host: PlayerDataTypes.Host,
    config: TransactionTypes.Config
): (TransactionTypes.Transactions, TransactionTypes.State)
    for _, hook in TransactionFormat.REQUIRED_HOOKS do
        if not host.supports(hook) then
            error(`transactions: this core does not call "{hook}" of a plug-in, which the module cannot do without`, 0)
        end
    end
    local state: TransactionTypes.State = {
        host = host,
        decisions = config.decisions,
        raise = host.services.report.fail,
        limits = {
            channel = config.channel or TransactionFormat.CHANNEL,
            abortSeconds = config.abortSeconds or TransactionFormat.ABORT_SECONDS,
            outcomesKept = config.outcomesKept or TransactionFormat.OUTCOMES_KEPT,
            maxParticipants = config.maxParticipants or TransactionFormat.MAX_PARTICIPANTS,
        },
        holds = {},
        started = 0,
        active = 0,
    }

    -- The slices a transaction touches are reserved until a saved write resolved it: nothing
    -- changes them meanwhile. The steps of the transaction itself are not stopped.
    local function reserved(session: PlayerDataTypes.Session, slice: string?): boolean
        local hold = state.holds[session.sessionId]
        if hold == nil or hold.phase == "applying" then
            return false
        end
        return slice == nil or table.find(hold.prepared.slices, slice) ~= nil
    end

    host.register({
        name = TransactionFormat.PLUGIN_NAME,
        zones = { TransactionFormat.ZONE },
        merge = function(_: string, stored: unknown, memory: unknown, _: PlayerDataTypes.SaveContext): unknown
            return mergeTransaction(stored, memory, state.limits.outcomesKept)
        end,
        afterSave = function(
            session: PlayerDataTypes.Session,
            outcome: PlayerDataTypes.SaveOutcome,
            seen: { [string]: unknown },
            save: PlayerDataTypes.SaveContext
        )
            settleSave(state, session, outcome, seen, save)
        end,
        resolveOnLoad = function(session: PlayerDataTypes.Session, seen: { [string]: unknown }): boolean
            return resolveLoad(state, session, seen)
        end,
        exitBlocked = function(session: PlayerDataTypes.Session, slice: string?): string?
            -- The record as a whole stays open: its other slices keep working.
            return if slice ~= nil and reserved(session, slice) then "Busy" else nil
        end,
        changeBlocked = function(session: PlayerDataTypes.Session, slice: string): string?
            return if reserved(session, slice) then "Busy" else nil
        end,
        beforeClose = function()
            -- The transactions in flight get a moment to decide. One that does not is left as its
            -- keys hold it: a release never drops a pending state, and the next owner resolves.
            local services = host.services
            local waited = 0
            while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do
                waited += services.tasks.wait(TransactionFormat.CLOSE_POLL_SECONDS)
            end
        end,
    })
    host.ended(function(session: PlayerDataTypes.Session)
        -- The reservation ends with the session. The key keeps what it holds.
        state.holds[session.sessionId] = nil
    end)

    local transactions: TransactionTypes.Transactions = {
        step = function(
            id: PlayerDataTypes.Id,
            operation: TransactionTypes.OperationRef,
            args: unknown
        ): PlayerDataTypes.Step
            return { id = id, operation = operation.name, args = args }
        end,
        transact = function(steps: { PlayerDataTypes.Step }): PlayerDataTypes.Pending<nil>
            return startTransaction(state, steps)
        end,
        outcome = function(id: string, ids: { PlayerDataTypes.Id }): TransactionTypes.Outcome?
            return outcomeOf(state, id, ids)
        end,
        busy = function(id: PlayerDataTypes.Id, slice: string?): boolean
            local session = host.sessionOf(host.recordOf(id))
            return session ~= nil and reserved(session, slice)
        end,
    }
    -- The state is returned for specs.
    return transactions, state
end

return createTransactions
