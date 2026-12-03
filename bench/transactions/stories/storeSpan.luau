-- The story of trades over three and four stores of one server (design 36): players on the players
-- instance, a world on the worlds instance, a chest on an instance of chests, a loot table on an
-- instance of loot tables, all one group of the transactions module. Each trade is one call:
-- three stores (a player feeds a chest, the chest gives to the world), or four (the player feeds
-- the chest, the chest feeds the loot table, the loot table pays the player, and the player pays
-- the world), or a plain move between a player and one of the three. Routing assumes no kind of
-- record: the operations are the same in every store, and each step goes to the instance that
-- holds its record.
--
-- Faults: a crash at a random write of any store, Unknown answers on every store and on the
-- decisions, players leaving with a trade in flight, the last player leaving, a shutdown; the next
-- server takes the three records. Checked: every item and coin across the records of all four
-- stores (one place each), every trade all or nothing, nothing stuck.
local KuraTypes = require("../../../src/KuraTypes")
local TradeTypes = require("../TradeTypes")
local awaitTrade = require("../awaitTrade")
local crashAtWrite = require("../crashAtWrite")
local itemsHeld = require("../itemsHeld")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002 }
-- The world, the chest and the loot table: the prefixes of their ids pick their instances
-- (`TransferFormat.EXTRA_INSTANCES`).
local PLOT, BOX, LOOT = "plot1", "box1", "loot1"
local PLACES = { PLOT, BOX, LOOT }

local storeSpan: TradeTypes.Scenario = {
    name = "storeSpan",
    summary = "Trades over three and four stores of one server (players, a world, a chest, a loot "
        .. "table), each one call across the instances of one group; crash at a random write, "
        .. "Unknown answers on every store, players leaving mid-trade, a shutdown; the next "
        .. "server takes the records.",
    proves = { "T2", "T1", "I1", "E2", "T6" },
    patterns = {},
    run = function(stage)
        local random = stage.random
        local options: TradeTypes.NodeOptions = { span = true }
        local a, b = stage.node("A", options), stage.node("B", options)
        for _, place in PLACES do
            stage.hold(a, place)
        end
        for _, userId in USERS do
            stage.join(a, userId)
        end
        for _, place in PLACES do
            stage.held(a, place, 30)
        end
        for _, userId in USERS do
            if stage.joined(a, userId, 30) then
                stage.mint(a, userId, 400)
                for _ = 1, 6 do
                    stage.mintItem(a, userId)
                end
            end
        end
        -- Stocks the chest and the loot table, and pays the world, in one four-store trade per player.
        for _, userId in USERS do
            local mine = itemsHeld(a, userId)
            if #mine >= 2 then
                local toBox, toLoot = mine[1], mine[2]
                awaitTrade(
                    stage,
                    stage.bundle(
                        a,
                        { { from = userId, to = BOX, item = toBox }, { from = userId, to = LOOT, item = toLoot } },
                        userId,
                        PLOT,
                        20
                    ),
                    10
                )
            end
        end
        stage.sleep(random.range(11, 14))
        troubleStores(stage, { "A", "B" }, random.integer(1, 5))
        crashAtWrite(stage, a, random.integer(1, 40), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

        local node = a
        -- Adds a leg that moves a random item `from` holds now to `to`, if it holds any.
        local function leg(legs: { TradeTypes.ItemLeg }, from: KuraTypes.Id, to: KuraTypes.Id)
            local list = itemsHeld(node, from)
            if #list > 0 then
                table.insert(legs, { from = from, to = to, item = list[random.integer(1, #list)] })
            end
        end
        -- Players arrive on a server and wait for their records.
        local function arrive(on: TradeTypes.Node): { number }
            for _, userId in USERS do
                stage.join(on, userId)
            end
            for _, userId in USERS do
                stage.joined(on, userId, 60)
            end
            return table.clone(USERS)
        end

        local present: { number } = table.clone(USERS)
        for _ = 1, 50 do
            stage.sleep(random.range(0.2, 2.5))
            if node.server.status() ~= "running" or (node == a and random.chance(0.03)) then
                if node == a and a.server.status() == "running" then
                    stage.shutdown(a)
                end
                node = b
                for _, place in PLACES do
                    stage.hold(b, place)
                end
                for _, place in PLACES do
                    stage.held(b, place, 120)
                end
                present = arrive(b)
            elseif #present == 0 then
                present = arrive(node)
            else
                local userId = present[random.integer(1, #present)]
                local legs: { TradeTypes.ItemLeg } = {}
                local trade: TradeTypes.Trade? = nil
                local roll = random.next()
                if roll < 0.35 then
                    -- Three stores: the player feeds the chest, the chest gives to the world.
                    leg(legs, userId, BOX)
                    leg(legs, BOX, PLOT)
                    trade = stage.bundle(node, legs, userId, BOX, random.integer(1, 5))
                elseif roll < 0.7 then
                    -- Four stores: player to chest, chest to loot table, loot table to player, and
                    -- the player pays the world.
                    leg(legs, userId, BOX)
                    leg(legs, BOX, LOOT)
                    leg(legs, LOOT, userId)
                    trade = stage.bundle(node, legs, userId, PLOT, random.integer(1, 5))
                else
                    -- A plain move between the player and one of the three, either way.
                    local place = PLACES[random.integer(1, #PLACES)]
                    if random.chance(0.5) then
                        leg(legs, userId, place)
                    else
                        leg(legs, place, userId)
                    end
                    trade = stage.bundle(node, legs, userId, place, random.integer(1, 5))
                end
                local after = random.next()
                if after < 0.08 then
                    -- This player leaves with the trade in flight.
                    stage.sleep(random.range(0, 0.3))
                    stage.leave(node, userId)
                    table.remove(present, table.find(present, userId) or 1)
                elseif after < 0.11 then
                    -- The last players leave: the server holds only the three records.
                    stage.sleep(random.range(0, 0.3))
                    for _, other in present do
                        stage.leave(node, other)
                    end
                    present = {}
                    stage.sleep(random.range(5, 15))
                end
                -- The next trade reads what the records hold once this one is settled.
                awaitTrade(stage, trade, 10)
            end
        end
        if random.chance(0.3) then
            stage.shutdown(node)
        end
        stage.sleep(30)
    end,
}

return storeSpan
