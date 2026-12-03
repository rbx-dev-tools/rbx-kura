-- The story of a world chest: a server holds a world with no player on it, players come, put items
-- and coins into its chest and take some out, and leave. Every move is a player record and the
-- world record together. The server crashes at a random write (any step of a move, over the
-- seeds), writes fail or land with an Unknown answer, a player leaves with a move in flight, the
-- last player leaves with a move in flight (the server then holds only the world), the server
-- shuts down, and the next server takes the world and finishes or undoes what was pending.
--
-- `split` keeps players and worlds in two instances of each server, and moves go through the
-- inbox (the only module that crosses instances); otherwise one instance holds both, and each
-- move is one transaction. Checked: every coin and item across all records of players and worlds,
-- with what is still on its way, no copy and no loss (checkCoins, checkItems), and nothing
-- pending at rest.
local TradeTypes = require("../TradeTypes")
local crashAtWrite = require("../crashAtWrite")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002, 1003 }
local CHEST = "chest1"

local function createChestStory(split: boolean): TradeTypes.Scenario
    return {
        name = if split then "worldChestSplit" else "worldChest",
        summary = "Players put items and coins into the chest of a world a server holds with no "
            .. "player, and take some out, "
            .. (if split
                then "through the inbox between two instances of the server"
                else "each move one transaction on one instance")
            .. "; crash at a random write, Unknown answers, a player and then the last player "
            .. "leaving with a move in flight, a shutdown; the next server takes the world.",
        proves = { "T4", "T2", "T3", "T1", "I1", "P1", "T6" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local options: TradeTypes.NodeOptions = { split = split }
            local a, b = stage.node("A", options), stage.node("B", options)
            stage.hold(a, CHEST)
            stage.held(a, CHEST, 30)
            -- The items of each player and of the chest, as far as the script knows; the library
            -- refuses what is not so.
            local owned: { [number]: { string } } = {}
            for _, userId in USERS do
                owned[userId] = {}
                stage.join(a, userId)
            end
            for _, userId in USERS do
                if stage.joined(a, userId, 30) then
                    stage.mint(a, userId, 300)
                    for _ = 1, 3 do
                        table.insert(owned[userId], stage.mintItem(a, userId) or "none")
                    end
                end
            end
            local inChest: { string } = {}
            stage.sleep(random.range(11, 14))
            troubleStores(stage, { "A", "B" }, random.integer(1, 4))
            crashAtWrite(stage, a, random.integer(1, 24), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

            local function move(node: TradeTypes.Node, from: number | string, to: number | string, item: string?)
                local amount = random.integer(1, 15)
                if split then
                    stage.send(node, from, to, item, amount)
                else
                    stage.move(node, from, to, item, amount)
                end
            end
            -- One move between a player and the chest, either way.
            local function act(node: TradeTypes.Node, userId: number)
                local items = owned[userId]
                if random.chance(0.55) and #items > 0 then
                    local item = table.remove(items, random.integer(1, #items))
                    move(node, userId, CHEST, item)
                    table.insert(inChest, item or "none")
                elseif #inChest > 0 then
                    local item = table.remove(inChest, random.integer(1, #inChest))
                    move(node, CHEST, userId, item)
                    table.insert(items, item or "none")
                else
                    move(node, userId, CHEST, nil)
                end
            end

            local node = a
            local present: { number } = table.clone(USERS)
            local elapsed = 0
            while elapsed < 150 do
                local wait = random.range(0.1, 2.5)
                stage.sleep(wait)
                elapsed += wait
                if node.server.status() ~= "running" or (node == a and random.chance(0.04)) then
                    -- The next server takes the world: it waits for the lease of a crashed holder,
                    -- or gets the record released by a shutdown. The players follow.
                    if node == a and a.server.status() == "running" then
                        stage.shutdown(a)
                    end
                    node = b
                    stage.hold(b, CHEST)
                    stage.held(b, CHEST, 120)
                    present = {}
                    for _, userId in USERS do
                        stage.join(b, userId)
                        table.insert(present, userId)
                    end
                    stage.sleep(random.range(3, 8))
                elseif #present == 0 then
                    -- Players come back to the world.
                    for _, userId in USERS do
                        stage.join(node, userId)
                        table.insert(present, userId)
                    end
                    stage.sleep(random.range(3, 8))
                else
                    local roll = random.next()
                    local userId = present[random.integer(1, #present)]
                    act(node, userId)
                    if roll < 0.1 then
                        -- This player leaves with the move in flight.
                        stage.sleep(random.range(0, 0.3))
                        stage.leave(node, userId)
                        local index = table.find(present, userId)
                        if index ~= nil then
                            table.remove(present, index)
                        end
                    elseif roll < 0.16 then
                        -- Every player leaves with the move in flight: the server holds only the
                        -- world.
                        stage.sleep(random.range(0, 0.3))
                        for _, other in present do
                            stage.leave(node, other)
                        end
                        present = {}
                        stage.sleep(random.range(5, 20))
                    end
                end
            end
            stage.sleep(30)
        end,
    }
end

return createChestStory
