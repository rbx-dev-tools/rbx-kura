local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")

local USERS = { 1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008 }
local STORES = { TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE }

local scenario: TradeTypes.Scenario = {
    name = "tradeSoup",
    summary = "Fifteen minutes of everything on three servers and eight players: trades, gifts, "
        .. "coins earned, players who change server, writes that fail or land and raise in "
        .. "either store, a server that freezes and wakes up, a server that crashes.",
    proves = { "T2", "T1", "I1", "E2", "P1", "T6" },
    patterns = {},
    run = function(stage)
        local world, random = stage.world, stage.random
        local nodes = { stage.node("A"), stage.node("B"), stage.node("C") }
        -- Where each player is, and the items each one was given, as far as the script knows.
        local at: { [number]: TradeTypes.Node } = {}
        local owned: { [number]: { string } } = {}
        for index, userId in USERS do
            local node = nodes[(index - 1) % #nodes + 1]
            at[userId] = node
            owned[userId] = {}
            stage.join(node, userId)
        end
        stage.sleep(5)
        for _, userId in USERS do
            stage.mint(at[userId], userId, 200)
        end

        local crashes, freezes = 0, 0
        local frozen: TradeTypes.Node? = nil
        local thawAt = 0
        local elapsed = 0
        while elapsed < 900 do
            local wait = random.range(0.2, 4)
            stage.sleep(wait)
            elapsed += wait
            if frozen ~= nil and elapsed >= thawAt then
                if frozen.server.status() == "frozen" then
                    frozen.server.thaw()
                end
                frozen = nil
            end
            local userId = USERS[random.integer(1, #USERS)]
            local node = at[userId]
            local roll = random.next()
            if roll < 0.2 then
                local item = stage.mintItem(node, userId)
                if item ~= nil then
                    table.insert(owned[userId], item)
                end
            elseif roll < 0.6 then
                -- A trade with another player of the same server, for an item the script thinks
                -- the seller has; the module refuses what is not so.
                local buyer = USERS[random.integer(1, #USERS)]
                local items = owned[userId]
                if buyer ~= userId and at[buyer] == node and #items > 0 then
                    local item = table.remove(items, random.integer(1, #items))
                    if item ~= nil then
                        local trade = stage.trade(node, userId, buyer, item, random.integer(1, 40))
                        -- The script does not wait for the result: either may trade it next.
                        table.insert(owned[if trade ~= nil and random.chance(0.5) then buyer else userId], item)
                    end
                end
            elseif roll < 0.7 then
                stage.gift(node, userId, USERS[random.integer(1, #USERS)], random.integer(1, 20))
            elseif roll < 0.8 then
                stage.mint(node, userId, random.integer(1, 30))
            elseif roll < 0.9 then
                local target = nodes[random.integer(1, #nodes)]
                if target ~= node and target.server.status() == "running" then
                    stage.leave(node, userId)
                    at[userId] = target
                    stage.join(target, userId)
                end
            elseif roll < 0.96 then
                world.faults.add({
                    kind = if random.chance(0.5) then "committedError" else "error",
                    op = "UpdateAsync",
                    store = STORES[random.integer(1, #STORES)],
                    server = nodes[random.integer(1, #nodes)].name,
                    chance = random.range(0.2, 0.8),
                    count = random.integer(1, 6),
                })
            elseif roll < 0.98 and freezes < 2 and frozen == nil and node.server.status() == "running" then
                freezes += 1
                frozen = node
                thawAt = elapsed + random.range(10, 90)
                node.server.freeze()
            elseif crashes < 1 and node.server.status() == "running" then
                crashes += 1
                node.server.crash()
                -- Its players come back on a server that still runs.
                for _, other in USERS do
                    if at[other] == node then
                        local target = nodes[random.integer(1, #nodes)]
                        if target.server.status() == "running" then
                            at[other] = target
                            stage.join(target, other)
                        end
                    end
                end
            end
        end
        if frozen ~= nil and frozen.server.status() == "frozen" then
            frozen.server.thaw()
        end
        stage.sleep(60)
    end,
}

return scenario
