-- The story of a chest two or three players empty at once (`docs/transactions.md`, "What a trade
-- costs"): the chest is a world record on the worlds instance of the server, the players are on
-- the players instance, one group of the transactions module (design 36). In each round every
-- player present reaches for the same item of the chest, in a random order, a few hundredths of a
-- second apart, and now and then one puts an item back.
--
-- `batched` plays the batched session: a player's moves pile up while the chest is open, an item
-- taken then put back cancels out, and the pile is committed as ONE transaction when the player
-- closes the chest, leaves, or every few seconds. A pile that holds an item another player took
-- first is refused whole, and none of its moves is applied; what was not committed when the server
-- crashes is lost as moves, never as items (it never left the chest). Without `batched`, each move
-- is its own transaction.
--
-- Faults: a crash at a random write, Unknown answers, a player leaving with a move in flight, the
-- last player leaving, a shutdown; the next server takes the chest. Checked: every item and coin
-- across every record (one place each), a refused move never applied (T2, E2, T3), nothing stuck.
local TradeTypes = require("../TradeTypes")
local awaitTrade = require("../awaitTrade")
local crashAtWrite = require("../crashAtWrite")
local itemsHeld = require("../itemsHeld")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002, 1003 }
local CHEST = "frenzy1"
-- The batched session commits at least this often, in seconds.
local COMMIT_SECONDS = 5

local function createFrenzyStory(batched: boolean): TradeTypes.Scenario
    return {
        name = if batched then "chestFrenzyBatched" else "chestFrenzy",
        summary = "Two or three players grab the same item of one chest in a random order, across two "
            .. "instances of one group, "
            .. (if batched
                then "each player's moves batched into one transaction per chest session"
                else "each move one transaction")
            .. "; crash at a random write, Unknown answers, a player and the last player leaving "
            .. "mid-move, a shutdown; the next server takes the chest.",
        proves = { "T2", "T1", "I1", "E2", "T6" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local options: TradeTypes.NodeOptions = { split = true }
            local a, b = stage.node("A", options), stage.node("B", options)
            local players: { number } = { table.unpack(USERS, 1, random.integer(2, 3)) }
            stage.hold(a, CHEST)
            stage.held(a, CHEST, 30)
            for _, userId in players do
                stage.join(a, userId)
            end
            for _, userId in players do
                if stage.joined(a, userId, 30) then
                    stage.mint(a, userId, 200)
                    for _ = 1, 4 do
                        local item = stage.mintItem(a, userId)
                        if item ~= nil then
                            -- Stocks the chest, one move per item, before the frenzy.
                            awaitTrade(stage, stage.move(a, userId, CHEST, item, 1), 10)
                        end
                    end
                end
            end
            stage.sleep(random.range(11, 14))
            troubleStores(stage, { "A", "B" }, random.integer(1, 4))
            crashAtWrite(stage, a, random.integer(1, 30), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

            local node = a
            -- The moves of each player's open chest session, and when it last committed.
            local piles: { [number]: { TradeTypes.ItemLeg } } = {}
            local since: { [number]: number } = {}
            local started: { TradeTypes.Trade } = {}
            local clock = 0
            local function keep(trade: TradeTypes.Trade?)
                if trade ~= nil then
                    table.insert(started, trade)
                end
            end
            local function commit(userId: number)
                local pile = piles[userId]
                piles[userId] = {}
                since[userId] = clock
                if pile ~= nil and #pile > 0 then
                    keep(stage.bundle(node, pile, userId, CHEST, 1))
                end
            end
            -- One move: at once, or into the player's pile, where the opposite move cancels it.
            local function reach(userId: number, from: number | string, to: number | string, item: string)
                if not batched then
                    keep(stage.bundle(node, { { from = from, to = to, item = item } }, userId, CHEST, 1))
                    return
                end
                local pile: { TradeTypes.ItemLeg } = piles[userId] or {}
                piles[userId] = pile
                for index, leg in pile do
                    if leg.item == item then
                        if leg.from == to then
                            table.remove(pile, index)
                        end
                        return
                    end
                end
                table.insert(pile, { from = from, to = to, item = item })
            end
            -- Players arrive on a server and wait for their records.
            local function arrive(on: TradeTypes.Node): { number }
                for _, userId in players do
                    stage.join(on, userId)
                end
                for _, userId in players do
                    stage.joined(on, userId, 60)
                end
                return table.clone(players)
            end

            local present: { number } = table.clone(players)
            for _ = 1, 40 do
                local wait = random.range(0.3, 3)
                stage.sleep(wait)
                clock += wait
                if node.server.status() ~= "running" or (node == a and random.chance(0.03)) then
                    -- The piles of a crashed server are lost; a shutdown closes the sessions first.
                    if node == a and a.server.status() == "running" then
                        for _, userId in present do
                            commit(userId)
                        end
                        stage.shutdown(a)
                    end
                    piles = {}
                    node = b
                    stage.hold(b, CHEST)
                    stage.held(b, CHEST, 120)
                    present = arrive(b)
                elseif #present == 0 then
                    present = arrive(node)
                else
                    local chest = itemsHeld(node, CHEST)
                    local order = table.clone(present)
                    for index = #order, 2, -1 do
                        local other = random.integer(1, index)
                        order[index], order[other] = order[other], order[index]
                    end
                    if #chest > 0 then
                        -- Everyone present grabs the same item, in a random order, a few hundredths
                        -- of a second apart; one of them gets it.
                        local item = chest[random.integer(1, #chest)]
                        for _, userId in order do
                            reach(userId, CHEST, userId, item)
                            stage.sleep(random.range(0, 0.05))
                        end
                    end
                    -- One puts an item back; everyone does when the chest is empty.
                    for index, userId in order do
                        local mine = itemsHeld(node, userId)
                        if #mine > 0 and ((index == 1 and random.chance(0.3)) or #chest == 0) then
                            reach(userId, userId, CHEST, mine[random.integer(1, #mine)])
                        end
                    end
                    local roll = random.next()
                    for _, userId in present do
                        if roll < 0.15 or clock - (since[userId] or 0) >= COMMIT_SECONDS then
                            -- Closes the chest, or the timer of the session commits.
                            commit(userId)
                        end
                    end
                    if roll < 0.08 then
                        -- This player leaves with the commit in flight.
                        local leaver = order[1]
                        stage.sleep(random.range(0, 0.3))
                        stage.leave(node, leaver)
                        table.remove(present, table.find(present, leaver) or 1)
                    elseif roll < 0.12 then
                        -- The last players leave with their commits in flight: the server holds
                        -- only the chest.
                        stage.sleep(random.range(0, 0.3))
                        for _, userId in present do
                            stage.leave(node, userId)
                        end
                        present = {}
                        stage.sleep(random.range(5, 15))
                    end
                    -- The next round reads what the records hold once these moves are settled.
                    for _, trade in started do
                        awaitTrade(stage, trade, 10)
                    end
                    table.clear(started)
                end
            end
            for _, userId in present do
                commit(userId)
            end
            if random.chance(0.3) then
                stage.shutdown(node)
            end
            stage.sleep(30)
        end,
    }
end

return createFrenzyStory
