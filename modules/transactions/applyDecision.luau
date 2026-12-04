-- Puts the decision of a transaction into the memory of one participant (design 11.4, steps 3
-- and 4). Never yields. Committed: the steps of the future state are applied, all or nothing,
-- and the next write is asked to record `applied`; aborted: the next write is asked to record
-- `aborted` and the data is left alone, since the prepare never changed it.
--
-- One write must carry the steps and their resolution together: a key that held the steps in its
-- data and the transaction still pending would have them applied a second time by its next
-- owner. So the resolution is asked BEFORE the steps run, and taken back if they are refused. A
-- snapshot can be taken while the steps run, by a listener they tell that starts a save: the core
-- keeps every slice before it tells anyone, so that snapshot holds all the steps, and the ask.
--
-- The steps of a committed transaction are applied as decided (`host.steps`, "decided"): no
-- plug-in is asked whether value may leave, a block of moves included, because that move was
-- decided at the prepare. The reservation kept every other change away from their slices since,
-- and still does while they run: the core lets the steps of this plug-in through its own
-- reservation, and nothing else, so a listener told of a step cannot change a reserved slice.
--
-- Returns false when the steps were refused: the lease is not open (no lease yet, a shutdown) or,
-- which is a defect, this build cannot run them any more (an operation it does not declare, one
-- that throws). The transaction then stays stored and its slices reserved; nothing is applied in
-- part and nothing is dropped. `first` says the steps were not tried before: a refusal that does
-- not pass by itself is counted once and reported with what the host said, the stack of the error
-- included, as a `TradeStuck` problem of this record (X8). Whatever the host does, the hold leaves "applying".
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local askWrite = require("./askWrite")
local asTable = Kura.internal.asTable
local exhaustiveMatch = Kura.internal.exhaustiveMatch
local safeRun = Kura.internal.safeRun

local function applyDecision(
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState,
    first: boolean
): boolean
    local host, prepared = hold.member.host, hold.prepared
    hold.decision = decision
    if first then
        host.log("transaction", hold.session, {
            outcome = if decision == "committed" then "Committed" else "Aborted",
            transaction = prepared.id,
        })
    end
    if decision == "aborted" then
        askWrite(host, hold.session, nil, { id = prepared.id, outcome = "aborted" })
        hold.phase = "asked"
        return true
    elseif decision == "committed" then
        local counterpart: string? = nil
        if #prepared.participants == 2 then
            local one, other = prepared.participants[1], prepared.participants[2]
            counterpart = if one == hold.name then other else one
        end
        local before = host.zone(hold.session, TransactionFormat.ZONE)
        askWrite(host, hold.session, nil, { id = prepared.id, outcome = "applied" })
        local tried: Kura.Tried? = nil
        hold.phase = "applying"
        local thrown = safeRun(function()
            tried = host.steps(hold.session, prepared.steps, "decided", counterpart, hold.member.plugin)
        end)
        if tried == nil or not tried.ok then
            -- Nothing was kept and nobody was told: the ask is taken back with no write between.
            host.setZone(hold.session, TransactionFormat.ZONE, before)
            hold.phase = "decided"
            local reason: Kura.Reason = if tried ~= nil then tried.reason or "Refused" else "Raised"
            if first and not TransactionFormat.TRANSIENT_REASONS[reason] then
                -- What the host answered with: the error of a step with its stack, the slice
                -- that is not reserved. `thrown` is a host that raised instead of answering.
                local said: unknown = tried and tried.detail
                local failure = asTable(said)
                if failure ~= nil and type(failure.traceback) == "string" then
                    -- A step that raised: the detail is its `Failure`.
                    said = failure.traceback
                end
                if tried == nil and thrown ~= nil then
                    said = thrown.traceback
                end
                local detail = if said ~= nil then `{reason}: {tostring(said)}` else reason
                host.services.report.count("transactions.stuck", 1)
                host.problem(
                    "TradeStuck",
                    hold.session.id,
                    `the committed transaction {prepared.id} cannot be applied to {hold.session.record} ({detail})`,
                    prepared.id
                )
            end
            return false
        end
        if hold.phase == "applying" then
            -- Unless a save started inside the steps already resolved the hold.
            hold.phase = "asked"
        end
        host.log("transaction", hold.session, {
            outcome = "Applied",
            transaction = prepared.id,
            counterpart = counterpart,
        })
        return true
    end
    return exhaustiveMatch(decision)
end

return applyDecision
