-- P6: a shared value several servers write applies each operation once, and moves value with a
-- player's record whole. Judged on the settled state (`restPass`), from the events the game
-- records (`useShared`):
--
--   bankDeposit   coins left a record for the guild's bank (`id`, `amount`)
--   shared        an operation was accepted: "withdraw", "join", "leave" (the record side) or
--                 "hatch" (the counter, through the player's record)
--   sharedEnd     what it settled with (`result` "done", or "<status>:<reason>")
--
-- The guild keeps a ledger by move id. A deposit holds there what left the record and did not
-- come back (`sent - received`), a withdrawal minus what the record was given; a move whose intent
-- still waits in its record may also hold nothing yet. Every ledger entry is a move of some record,
-- the bank is the sum of its ledger and never negative. A record is a member (`guild`) exactly when
-- the guild lists it, unless one of its joins or leaves still waits. The counter holds every hatch
-- that settled done, and no more than were accepted and not refused (a hatch whose intent still
-- waits in its record may be counted or not yet).
local GameTypes = require("../game/GameTypes")
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

type Move = { user: number, amount: number, deposit: boolean, t: number }

local function numberOf(value: unknown): number
    return if type(value) == "number" then value else 0
end

local checkShared: InvariantTypes.Check = function(facts, report)
    local layout, backend = facts.adapter.shared, facts.backend
    if layout == nil or backend == nil then
        return
    end
    local function breach(rule: string, detail: string, user: number?)
        table.insert(report.violations, { id = "P6", rule = rule, t = facts.restAt, user = user, detail = detail })
    end

    local moves: { [string]: Move } = {}
    local toggles: { [number]: { string } } = {}
    local hatched, done, refused = 0, 0, 0
    for _, event in facts.events do
        local id, user = event.id, event.user
        if id == nil or user == nil or facts.erasedAt[user] ~= nil then
            continue
        end
        if event.kind == "bankDeposit" or (event.kind == "shared" and event.detail == "withdraw") then
            moves[id] = { user = user, amount = event.amount or 0, deposit = event.kind == "bankDeposit", t = event.t }
        elseif event.kind == "shared" and (event.detail == "join" or event.detail == "leave") then
            local list = toggles[user] or {}
            table.insert(list, id)
            toggles[user] = list
        elseif event.kind == "shared" and event.detail == "hatch" then
            hatched += 1
        elseif event.kind == "sharedEnd" and event.detail == "hatch" then
            if event.result == "done" then
                done += 1
            elseif event.result ~= nil and string.sub(event.result, 1, 7) == "failed:" then
                refused += 1
            end
        end
    end
    if next(moves) == nil and next(toggles) == nil and hatched == 0 then
        return
    end
    local settled = facts.settled
    local profiles, transit = settled.profiles, settled.transit

    local guild = layout.read((backend.read(layout.guild.store, layout.guild.key)))
    local ledger: { [string]: unknown } = {}
    local members: { [string]: unknown } = {}
    local bank = 0
    if guild ~= nil then
        ledger = if type(guild.ledger) == "table" then guild.ledger :: { [string]: unknown } else {}
        members = if type(guild.members) == "table" then guild.members :: { [string]: unknown } else {}
        bank = numberOf(guild.bank)
    end

    local total = 0
    for _, id in sortedKeys(ledger) do
        local held = numberOf(ledger[id])
        total += held
        if moves[id] == nil and held ~= 0 then
            breach("the bank holds a move no record made", `{id}: {held}`)
        end
    end
    if total ~= bank then
        breach("the bank is not the sum of its ledger", `bank {bank}, ledger {total}`)
    end
    if bank < 0 then
        breach("the bank went below zero", `bank {bank}`)
    end

    local empty: GameTypes.GameData? = nil
    for _, id in sortedKeys(moves) do
        local move = moves[id]
        local own = profiles[move.user] or empty
        local held = numberOf(ledger[id])
        local expected = 0
        if own ~= nil and move.deposit then
            expected = (own.sent[id] or 0) - (own.received[id] or 0)
        elseif own ~= nil then
            expected = -(own.received[id] or 0)
        end
        local waits = transit[id] == true
        if
            held ~= expected
            and not (waits and (held == 0 or held == (if move.deposit then move.amount else -move.amount)))
        then
            local what = if move.deposit then "deposit" else "withdrawal"
            breach(
                if math.abs(held) > move.amount
                    then "a move was applied to the bank more than once"
                    else "the bank and the record disagree on a move",
                `{what} {id} of {move.amount}: the bank holds {held}, the record says {expected}`,
                move.user
            )
        end
    end

    for _, user in sortedKeys(profiles) do
        local data = profiles[user]
        if facts.erasedAt[user] ~= nil then
            continue
        end
        local listed = members[tostring(user)] == true
        local marked = data.guild ~= nil
        if listed ~= marked then
            local waits = false
            local ids: { string } = toggles[user] or {}
            for _, id in ids do
                waits = waits or transit[id] == true
            end
            if not waits then
                breach(
                    "the record and the guild disagree on a member",
                    if listed then "listed, the record has no mark" else `marked {data.guild}, not listed`,
                    user
                )
            end
        end
    end

    local eggs = layout.read((backend.read(layout.eggs.store, layout.eggs.key)))
    local count = if eggs ~= nil then numberOf(eggs.count) else 0
    if count < done then
        breach("a counted operation that settled done is missing", `count {count}, done {done}`)
    elseif count > hatched - refused then
        breach(
            "the counter counted an operation more than once",
            `count {count}, accepted {hatched}, refused {refused}`
        )
    end
end

return checkShared
