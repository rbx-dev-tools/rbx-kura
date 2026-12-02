-- Builds the transactions module on the host of an instance of the core (design 11.1, 11.4):
-- registers its plug-in and returns its API. A game calls `createTransactions`, which passes the
-- host of its instance; specs and the bench pass a host with members replaced.
--
--   local transactions = registerTransactions(playerData.host)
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
local createDecisionStore = require("./createDecisionStore")
local mergeTransaction = require("./mergeTransaction")
local outcomeOf = require("./outcomeOf")
local reserves = require("./reserves")
local resolveLoad = require("./resolveLoad")
local settleSave = require("./settleSave")
local startTransaction = require("./startTransaction")

local function registerTransactions(
    host: PlayerDataTypes.Host,
    config: TransactionTypes.Config?
): (TransactionTypes.Transactions, TransactionTypes.State)
    local given: TransactionTypes.Config = config or {}
    for _, hook in TransactionFormat.REQUIRED_HOOKS do
        if not host.supports(hook) then
            error(`transactions: this core does not call "{hook}" of a plug-in, which the module cannot do without`, 0)
        end
    end
    -- The decision store the game gave, or the built-in one, named by the naming function.
    local decisions: TransactionTypes.DecisionStore
    local decisionStore: string? = nil
    local supplied = given.decisions
    if supplied ~= nil then
        decisions = supplied
    else
        decisions, decisionStore = createDecisionStore(host)
    end
    -- The plug-in and the state name each other: the hooks read the state, and the state keeps
    -- the plug-in, which is how the core knows whose decided steps it is asked to run.
    local state: TransactionTypes.State
    local plugin: PlayerDataTypes.Plugin = {
        name = TransactionFormat.PLUGIN_NAME,
        zones = { TransactionFormat.ZONE },
        -- A transaction moves value between records: the unlocked mode refuses the module (C3).
        movesValue = true,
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
        changeBlocked = function(session: PlayerDataTypes.Session, slice: string): PlayerDataTypes.Reason?
            -- The slices a transaction touches are reserved until its steps are in memory or it
            -- is aborted (`reserves`): nothing else changes them meanwhile. Value cannot leave a
            -- slice nothing may change, so the module needs no `moveBlocked`. The record as a
            -- whole stays open: its other slices keep working.
            return if reserves(state.holds[session.sessionId], slice) then "Busy" else nil
        end,
        beforeClose = function()
            -- The transactions in flight get a moment to decide. One that does not is left as its
            -- keys hold it: a release drops a pending state only for the outcome this server
            -- decided, and the next owner resolves the rest.
            local services = host.services
            local waited = 0
            while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do
                waited += services.tasks.wait(TransactionFormat.CLOSE_POLL_SECONDS)
            end
        end,
    }
    state = {
        host = host,
        plugin = plugin,
        decisions = decisions,
        decisionStore = decisionStore,
        raise = host.services.report.fail,
        limits = {
            channel = given.channel or TransactionFormat.CHANNEL,
            abortSeconds = given.abortSeconds or TransactionFormat.ABORT_SECONDS,
            outcomesKept = given.outcomesKept or TransactionFormat.OUTCOMES_KEPT,
            maxParticipants = given.maxParticipants or TransactionFormat.MAX_PARTICIPANTS,
        },
        holds = {},
        started = 0,
        active = 0,
    }

    host.register(plugin)
    host.ended(function(session: PlayerDataTypes.Session)
        -- The reservation ends with the session. The key keeps what it holds.
        state.holds[session.sessionId] = nil
    end)

    local transactions: TransactionTypes.Transactions = {
        step = function<A, R, T>(
            id: PlayerDataTypes.Id,
            operation: PlayerDataTypes.Operation<A, R, T>,
            args: A
        ): PlayerDataTypes.OperationStep
            return { kind = "operation", id = id, operation = operation.name, args = args }
        end,
        transact = function(steps: { PlayerDataTypes.OperationStep }): PlayerDataTypes.Pending<nil>
            return startTransaction(state, steps)
        end,
        outcome = function(id: string, ids: { PlayerDataTypes.Id }): TransactionTypes.Outcome?
            return outcomeOf(state, id, ids)
        end,
        busy = function(id: PlayerDataTypes.Id, slice: string?): boolean
            local session = host.sessionOf(host.recordOf(id))
            return session ~= nil and reserves(state.holds[session.sessionId], slice)
        end,
    }
    -- The state is returned for specs.
    return transactions, state
end

return registerTransactions
