-- T1 to T4 and I1: value is conserved across transfers, judged on what the stores hold at rest.
--
-- Every transfer is kept by id on both sides, so each side can be found, or not, in the final
-- state. A credit that is durable without its debit is value created (a duplicate), and so is a
-- credit applied twice. A debit durable without its credit is value destroyed, unless the transfer
-- still waits in an outbox or an inbox: it is then in transit, counted apart, neither lost nor
-- doubled. A gift or a trade that went through the library's transaction is judged as T2 (all or
-- nothing), one the library carried as a transfer as T3 (exactly once), one the game did by hand
-- as T1, a deposit into a world chest as T4. Destroyed value is a breach only where the library
-- promised the move whole (T2, T3, and a deposit it carried). A unique item must end in at most
-- one container (I1). An item in none is counted as lost, and breaches T1 once a record held it:
-- it then vanished from the keys. An item dropped and never picked up is excused only on a library
-- that keeps dropped items in server memory; one that keeps them in their record (`drops`) holds
-- them in a key at every instant. Judged on the settled state, once every player came back
-- (`restPass`), as T6 is.
local GameFormat = require("../game/GameFormat")
local GameTypes = require("../game/GameTypes")
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local function sum(amounts: { [string]: number }): number
    local total = 0
    for _, amount in amounts do
        total += amount
    end
    return total
end

type Move = {
    -- The requirement the move is judged under, and whether the library promised it whole.
    id: string,
    promised: boolean,
    key: string,
    t: number,
    user: number?,
    what: string,
    amount: number,
    debit: boolean,
    -- How many coins the target was credited for this move.
    credited: number,
}

local checkConservation: InvariantTypes.Check = function(facts, report)
    local settled, metrics = facts.settled, report.metrics
    local profiles, chest = settled.profiles, settled.chest
    -- A library that keeps a dropped item in its record (`drops`) holds it in a key until a pick-up:
    -- its last drop excuses nothing.
    local keepsDrops = facts.adapter.capabilities.drops == true
    -- The items some key held at some point before rest, which then belonged to a record.
    local durable: { [string]: boolean } = {}
    for _, list in facts.commits do
        for _, commit in list do
            local data = commit.stored.data
            if data ~= nil then
                for id in data.items do
                    durable[id] = true
                end
                local ground: { [string]: boolean } = data.ground or {}
                for id in ground do
                    durable[id] = true
                end
            end
        end
    end
    local transacted: { [string]: boolean } = {}
    local buggy: { [number]: boolean } = {}
    -- An item dropped and never picked up lies on the ground of a server: gone with it, by the
    -- rules of the game, and not a loss of saved data.
    local onGround: { [string]: boolean } = {}
    for _, event in facts.events do
        if (event.kind == "giftEnd" or event.kind == "tradeEnd") and event.id then
            transacted[event.id] = true
        elseif event.kind == "bug" and event.user then
            buggy[event.user] = true
        elseif event.id and (event.kind == "drop" or event.kind == "pickUp") then
            onGround[event.id] = event.kind == "drop"
        end
    end

    local function violate(move: Move, rule: string)
        table.insert(report.violations, { id = move.id, rule = rule, t = move.t, user = move.user, detail = move.what })
    end

    local function judge(move: Move)
        if facts.abandoned[move.key] and (move.debit or move.credited > 0) then
            violate(move, "a transaction reported abandoned left changes behind")
        end
        if move.credited > move.amount then
            metrics.coinsDuplicated += move.credited - move.amount
            violate(move, "a transfer was credited more than once (value duplicated)")
        elseif move.credited > 0 and not move.debit then
            metrics.coinsDuplicated += move.amount
            violate(move, "credit durable without its debit (value duplicated)")
        elseif move.debit and move.credited == 0 then
            if settled.transit[move.key] then
                metrics.coinsInTransit += move.amount
                return
            end
            -- Destroyed value is a loss, counted; it only breaks a guarantee when the library
            -- promised the move whole.
            metrics.coinsDestroyed += move.amount
            if move.promised then
                violate(move, "debit durable without its credit (value destroyed)")
            end
        end
    end

    -- The unique items that went through an erased or a restored player: a restore brings back a
    -- version from before they came or left, and an erasure takes them with the record (X2, X5).
    -- A trade names its item in `key`, the other moves in `id`.
    local rewound: { [string]: boolean } = {}
    for _, event in facts.events do
        local user, other = event.user, event.other
        local touched = (user ~= nil and (facts.erasedAt[user] ~= nil or facts.restoredAt[user] ~= nil))
            or (other ~= nil and (facts.erasedAt[other] ~= nil or facts.restoredAt[other] ~= nil))
        if touched then
            local id, key = event.id, event.key
            if id ~= nil then
                rewound[id] = true
            end
            if key ~= nil then
                rewound[key] = true
            end
        end
    end
    local empty: GameTypes.GameData? = nil
    for _, event in facts.events do
        local id, user = event.id, event.user
        -- What an erased player gave, received or owned went with the record, and so did what a
        -- restored one moved after the version a tool brought back (X2).
        local erased = (user ~= nil and (facts.erasedAt[user] ~= nil or facts.restoredAt[user] ~= nil))
            or (event.other ~= nil and (facts.erasedAt[event.other] ~= nil or facts.restoredAt[event.other] ~= nil))
        if id and user and not erased then
            local own = profiles[user] or empty
            local sent = event.result == "sent"
            if (event.kind == "gift" or event.kind == "trade") and event.other then
                local other = profiles[event.other] or empty
                local rule = if transacted[id] then "T2" elseif sent then "T3" else "T1"
                judge({
                    id = rule,
                    promised = rule ~= "T1",
                    key = id,
                    t = event.t,
                    user = user,
                    what = `{event.kind} {id} of {event.amount} to {event.other}`,
                    amount = event.amount or 0,
                    debit = own ~= nil and own.sent[id] ~= nil,
                    credited = if other then other.received[id] or 0 else 0,
                })
            elseif event.kind == "depositCoins" then
                judge({
                    id = "T4",
                    promised = sent,
                    key = id,
                    t = event.t,
                    user = user,
                    what = `deposit {id} of {event.amount}`,
                    amount = event.amount or 0,
                    debit = own ~= nil and own.deposits[id] ~= nil,
                    credited = if chest.deposits[id] ~= nil then event.amount or 0 else 0,
                })
            elseif event.kind == "mint" and not rewound[id] then
                local holders: { string } = {}
                for _, holder in sortedKeys(profiles) do
                    -- An item on the ground of a library that keeps it in its record is still there.
                    local data = profiles[holder]
                    if data.items[id] or (data.ground ~= nil and data.ground[id]) then
                        table.insert(holders, tostring(holder))
                    end
                end
                if chest.items[id] then
                    table.insert(holders, "chest")
                end
                if #holders > 1 then
                    table.insert(report.violations, {
                        id = "I1",
                        rule = "unique item in more than one container",
                        t = event.t,
                        user = user,
                        detail = `{id} is held by {table.concat(holders, " and ")}`,
                    })
                elseif #holders == 0 and (keepsDrops or not onGround[id]) and not settled.transit[id] then
                    metrics.itemsLost += 1
                    if durable[id] then
                        table.insert(report.violations, {
                            id = "T1",
                            rule = "a unique item a record held is in no container at rest (value destroyed)",
                            t = event.t,
                            user = user,
                            detail = id,
                        })
                    end
                end
            end
        end
    end

    -- A profile must add up: this catches a library that merges or half-writes, and the bench
    -- itself. A profile the value-creating bug touched cannot, by the nature of the bug, and neither
    -- can one whose data is corrupt.
    for _, user in sortedKeys(profiles) do
        local data = profiles[user]
        local expected = GameFormat.EARN_COINS * data.earned
            + GameFormat.PRODUCT_COINS * (sum(data.purchases) - sum(data.refunds))
            + sum(data.received)
            - sum(data.sent)
            - sum(data.deposits)
        local stored = settled.stored[user]
        local corrupt = stored ~= nil and stored.corrupt == true
        if data.coins ~= expected and not buggy[user] and not corrupt then
            table.insert(report.violations, {
                id = "CHECK",
                rule = "a stored profile does not add up",
                t = facts.restAt,
                user = user,
                detail = `{data.coins} coins stored, {expected} by its own records`,
            })
        end
    end
end

return checkConservation
