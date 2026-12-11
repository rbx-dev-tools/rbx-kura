-- P6: each answer the shared mode gives is one a single copy of the value could have given. Where
-- `checkShared` judges the settled state, this judges every answer (done, refused), against a
-- sequential model of each object (`bankModel`, `membersModel`, `counterModel`): there must be one
-- order of the operations, consistent with real time, in which the model gives every answer and
-- ends on what the keys hold at rest (`checkLinearizable`). A withdrawal refused while every
-- possible order had the coins leaves the bank whole, and only this sees it.
--
-- The history is read from the events of `useShared` (`readSharedCalls`), on the clock of their
-- sequence numbers. An operation is called when the library accepted it and returns when it settled;
-- the shared write that decides it lands in between. One that never settled, or settled
-- `unresolved` (its session ended first, or its writer was forgotten), has an unknown outcome: it
-- may have applied at any point after its call, or never. The read at rest pins some of them: the
-- bank's ledger says which moves applied (each then applied before the read), and since hatches
-- all answer done and commute, the count says how many of them did, and which does not matter.
-- The members' unknown joins and leaves stay free.
--
-- The writes of the guild's key order the search of the bank, and only that: a move is tried first
-- where the first write that holds it in the ledger stands (`hint`). A write that landed while its
-- call raised is answered much later, when it is sent again and its writer's log answers it; in
-- the order of the answers the search then places a whole batch far too late, and went past its
-- budget looking for where it belongs (seed 18 of `sharedBankCached`). The hint never changes a
-- verdict: an order is accepted only on the answers and the times of the calls and returns, so the
-- check still judges what the players were told, not how the module decided it.
local InvariantTypes = require("./InvariantTypes")
local LinearizableTypes = require("../libraries/LinearizableTypes")
local SharedAnswerFormat = require("./SharedAnswerFormat")
local SharedAnswerTypes = require("./SharedAnswerTypes")
local bankModel = require("./bankModel")
local checkLinearizable = require("../libraries/checkLinearizable")
local counterModel = require("./counterModel")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")
local membersModel = require("./membersModel")
local readSharedCalls = require("./readSharedCalls")

local function numberOf(value: unknown): number
    return if type(value) == "number" then value else 0
end

-- The answer recorded for a call: "done", the reason of a refusal, or nil when not known.
local function outputOf(call: SharedAnswerTypes.SharedCall): string?
    local result = call.result
    if result == SharedAnswerFormat.DONE then
        return result
    elseif result ~= nil and string.sub(result, 1, #SharedAnswerFormat.FAILED) == SharedAnswerFormat.FAILED then
        return string.sub(result, #SharedAnswerFormat.FAILED + 1)
    end
    return nil
end

local function operationOf<I>(call: SharedAnswerTypes.SharedCall, input: I): LinearizableTypes.Operation<I>
    local output = outputOf(call)
    local ends = if call.retAt ~= nil then string.format("%.2f", call.retAt) else "never"
    local what = if call.kind == "deposit" or call.kind == "withdraw"
        then `{call.kind} {call.id} of {call.amount}`
        else `{call.kind} {call.id}`
    return {
        id = call.id,
        call = call.call,
        ret = if output ~= nil and call.ret ~= nil then call.ret else math.huge,
        input = input,
        output = output,
        text = `{what} by {call.user} at {string.format("%.2f", call.callAt)} to {ends}`,
    }
end

local checkSharedAnswers: InvariantTypes.Check = function(facts, report)
    local layout, backend = facts.adapter.shared, facts.backend
    if layout == nil or backend == nil or #facts.events == 0 then
        return
    end
    local calls = readSharedCalls(facts.events, facts.erasedAt)
    if #calls == 0 then
        return
    end
    local callsById: { [string]: SharedAnswerTypes.SharedCall } = {}
    for _, call in calls do
        callsById[call.id] = call
    end
    -- After every event: an operation pinned as applied returns, then the read at rest is made.
    local last = facts.events[#facts.events].seq
    local pinnedAt, readAt = last + 1, last + 2

    local guild = layout.read((backend.read(layout.guild.store, layout.guild.key)))
    local ledger: { [string]: unknown } = {}
    local listed: SharedAnswerTypes.Members = {}
    local bank = 0
    if guild ~= nil then
        ledger = if type(guild.ledger) == "table" then guild.ledger :: { [string]: unknown } else {}
        bank = numberOf(guild.bank)
        if type(guild.members) == "table" then
            for user, member in guild.members :: { [unknown]: unknown } do
                if type(user) == "string" and member == true then
                    listed[user] = true
                end
            end
        end
    end
    -- Where each move of the bank first stands in the ledger of a write of the guild's key.
    local firstHeld: { [string]: number } = {}
    for _, event in facts.events do
        if event.kind == "commit" and event.store == layout.guild.store and event.key == layout.guild.key then
            local written = layout.read(event.value)
            local entries = if written ~= nil then written.ledger else nil
            if type(entries) == "table" then
                for id in entries :: { [unknown]: unknown } do
                    if type(id) == "string" and firstHeld[id] == nil then
                        firstHeld[id] = event.seq
                    end
                end
            end
        end
    end
    local eggs = layout.read((backend.read(layout.eggs.store, layout.eggs.key)))
    local count = if eggs ~= nil then numberOf(eggs.count) else 0

    local function judge<S, I>(
        object: string,
        operations: { LinearizableTypes.Operation<I> },
        model: LinearizableTypes.Model<S, I>
    )
        if #operations <= 1 then
            return
        end
        local verdict = checkLinearizable(operations, model)

        if verdict.phase == "linearizable" then
            return
        elseif verdict.phase == "undecided" then
            table.insert(report.violations, {
                id = "P6",
                rule = "the answers of a shared value could not be judged",
                t = facts.restAt,
                detail = `{object}: no verdict after {verdict.steps} steps of the search`,
            })
        elseif verdict.phase == "violated" then
            local stuck = verdict.stuck or ""
            local call = callsById[stuck]
            local stuckText = "the read at rest"
            for _, operation in operations do
                if operation.id == stuck then
                    stuckText = `{operation.text} -> {operation.output or "unknown"}`
                end
            end
            local timeline = string.gsub(verdict.timeline, "\n", "\n    ")
            table.insert(report.violations, {
                id = "P6",
                rule = "an answer of a shared value fits no order of the operations",
                t = if call ~= nil then call.retAt or call.callAt else facts.restAt,
                user = if call ~= nil then call.user else nil,
                detail = `{object}: {stuckText}; {#verdict.conflict} of the {#operations} answers already `
                    .. `conflict, drawn with what ran alongside:\n    {timeline}`,
            })
        else
            exhaustiveMatch(verdict.phase)
        end
    end

    local bankOperations: { LinearizableTypes.Operation<SharedAnswerTypes.BankInput> } = {}
    local memberOperations: { LinearizableTypes.Operation<SharedAnswerTypes.MembersInput> } = {}
    local hatches: { LinearizableTypes.Operation<SharedAnswerTypes.CounterInput> } = {}
    local unknownHatches: { LinearizableTypes.Operation<SharedAnswerTypes.CounterInput> } = {}
    local hatchesDone = 0
    for _, call in calls do
        local kind = call.kind
        if kind == "deposit" or kind == "withdraw" then
            local input: SharedAnswerTypes.BankInput =
                { kind = if kind == "deposit" then "deposit" else "withdraw", amount = call.amount }
            local operation = operationOf(call, input)
            operation.hint = firstHeld[call.id]
            if operation.output == nil then
                -- The ledger tells whether a move of unknown outcome applied.
                if numberOf(ledger[call.id]) == 0 then
                    continue
                end
                operation.output, operation.ret = SharedAnswerFormat.DONE, pinnedAt
            end
            table.insert(bankOperations, operation)
        elseif kind == "join" or kind == "leave" then
            local input: SharedAnswerTypes.MembersInput =
                { kind = if kind == "join" then "join" else "leave", user = tostring(call.user) }
            table.insert(memberOperations, operationOf(call, input))
        elseif kind == "hatch" then
            local input: SharedAnswerTypes.CounterInput = { kind = "hatch" }
            local operation = operationOf(call, input)
            if operation.output == nil then
                table.insert(unknownHatches, operation)
            else
                hatchesDone += if operation.output == SharedAnswerFormat.DONE then 1 else 0
                table.insert(hatches, operation)
            end
        end
    end
    -- As many hatches of unknown outcome as the count holds beyond those done, the first ones.
    for index = 1, math.min(#unknownHatches, count - hatchesDone) do
        local operation = unknownHatches[index]
        operation.output, operation.ret = SharedAnswerFormat.DONE, pinnedAt
        table.insert(hatches, operation)
    end

    local function readOf<I>(input: I, output: string): LinearizableTypes.Operation<I>
        return { id = "rest", call = readAt, ret = readAt, input = input, output = output, text = "the read at rest" }
    end
    if #bankOperations > 0 then
        local read: SharedAnswerTypes.BankInput = { kind = "read", amount = 0 }
        table.insert(bankOperations, readOf(read, bankModel.key(bank)))
        judge("bank", bankOperations, bankModel)
    end
    if #memberOperations > 0 then
        local read: SharedAnswerTypes.MembersInput = { kind = "read", user = "" }
        table.insert(memberOperations, readOf(read, membersModel.key(listed)))
        judge("members", memberOperations, membersModel)
    end
    if #hatches > 0 or #unknownHatches > 0 then
        local read: SharedAnswerTypes.CounterInput = { kind = "read" }
        table.insert(hatches, readOf(read, counterModel.key(count)))
        judge("counter", hatches, counterModel)
    end
end

return checkSharedAnswers
