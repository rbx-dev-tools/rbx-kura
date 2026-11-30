-- T1, T2, T4 and I1: value is conserved across transfers, judged on what the stores hold at rest.
--
-- Every transfer is kept by id on both sides, so each side can be found, or not, in the final
-- state. A credit that is durable without its debit is value created (a duplicate); a debit durable
-- without its credit is value destroyed. A gift that went through the library's transaction is
-- judged as T2 (all or nothing), a plain one as T1, a deposit into the world chest as T4. A unique
-- item must end in at most one container (I1); an item in none is counted as lost, not as a breach.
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

local checkConservation: InvariantTypes.Check = function(facts, report)
    local profiles, chest, metrics = facts.finalProfiles, facts.finalChest, report.metrics
    local transacted: { [string]: boolean } = {}
    for _, event in facts.events do
        if event.kind == "giftEnd" and event.id then
            transacted[event.id] = true
        end
    end

    local function judge(
        id: string,
        t: number,
        user: number?,
        what: string,
        debit: boolean,
        credit: boolean,
        amount: number
    )
        if credit and not debit then
            metrics.coinsDuplicated += amount
            table.insert(report.violations, {
                id = id,
                rule = "credit durable without its debit (value duplicated)",
                t = t,
                user = user,
                detail = what,
            })
        elseif debit and not credit then
            -- Destroyed value is a loss, counted; it only breaks a guarantee when the transfer was
            -- promised whole (a transaction).
            metrics.coinsDestroyed += amount
            local whole: string = "T2"
            if id == whole then
                table.insert(report.violations, {
                    id = whole,
                    rule = "debit durable without its credit (value destroyed)",
                    t = t,
                    user = user,
                    detail = what,
                })
            end
        end
    end

    -- An item dropped and never picked up lies on the ground of a server: gone with it, by the
    -- rules of the game, and not a loss of saved data.
    local onGround: { [string]: boolean } = {}
    for _, event in facts.events do
        if event.id and (event.kind == "drop" or event.kind == "pickUp") then
            onGround[event.id] = event.kind == "drop"
        end
    end

    local empty: GameTypes.GameData? = nil
    for _, event in facts.events do
        local id, user = event.id, event.user
        if id and user then
            local own = profiles[user] or empty
            if event.kind == "gift" and event.other then
                local other = profiles[event.other] or empty
                local debit = own ~= nil and own.sent[id] ~= nil
                local credit = other ~= nil and other.received[id] ~= nil
                local rule = if transacted[id] then "T2" else "T1"
                judge(
                    rule,
                    event.t,
                    user,
                    `gift {id} of {event.amount} to {event.other}`,
                    debit,
                    credit,
                    event.amount or 0
                )
            elseif event.kind == "depositCoins" then
                local debit = own ~= nil and own.deposits[id] ~= nil
                judge(
                    "T4",
                    event.t,
                    user,
                    `deposit {id} of {event.amount}`,
                    debit,
                    chest.deposits[id] ~= nil,
                    event.amount or 0
                )
            elseif event.kind == "mint" then
                local holders: { string } = {}
                for _, holder in sortedKeys(profiles) do
                    if profiles[holder].items[id] then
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
                elseif #holders == 0 and not onGround[id] then
                    metrics.itemsLost += 1
                end
            end
        end
    end

    -- A profile must add up: this catches a library that merges or half-writes, and the bench itself.
    for _, user in sortedKeys(profiles) do
        local data = profiles[user]
        local expected = GameFormat.EARN_COINS * data.earned
            + GameFormat.PRODUCT_COINS * sum(data.purchases)
            + sum(data.received)
            - sum(data.sent)
            - sum(data.deposits)
        if data.coins ~= expected then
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
