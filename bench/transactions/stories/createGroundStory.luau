-- The story of items dropped on the ground of a world, kept in the world record so that they stay
-- there when the dropper leaves (the drops module keeps a dropped item in the dropper's record and
-- gives it back when the dropper leaves: `docs/transactions.md`, "A world and its index"). A
-- player drops an item into the world, two other players race to pick it up at the same instant,
-- the dropper leaves with the drop in flight, the server crashes at a random write, and sometimes
-- every player leaves and the server crashes with nobody left; the next server takes the world
-- and a player picks up what still lies there.
--
-- `split` keeps players and worlds in two instances and moves through the inbox; otherwise one
-- instance and one transaction per move. Checked: every item and coin across all records of
-- players and worlds, no copy and no loss; one of the two racers gets the item, never both.
local TradeTypes = require("../TradeTypes")
local crashAtWrite = require("../crashAtWrite")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002, 1003 }
local GROUND = "ground1"

local function createGroundStory(split: boolean): TradeTypes.Scenario
    return {
        name = if split then "groundDropSplit" else "groundDrop",
        summary = "A player drops an item into a world record and two others race to pick it up, "
            .. (if split then "through the inbox between two instances" else "each move one transaction")
            .. "; the dropper leaves mid-drop, crash at a random write, Unknown answers, and a crash "
            .. "with nobody left; the next server takes the world and the item is picked up there.",
        proves = { "T4", "T2", "T3", "T1", "I1", "P1", "T6" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local options: TradeTypes.NodeOptions = { split = split }
            local a, b = stage.node("A", options), stage.node("B", options)
            stage.hold(a, GROUND)
            stage.held(a, GROUND, 30)
            local owned: { [number]: { string } } = {}
            for _, userId in USERS do
                owned[userId] = {}
                stage.join(a, userId)
            end
            for _, userId in USERS do
                if stage.joined(a, userId, 30) then
                    stage.mint(a, userId, 100)
                    for _ = 1, 3 do
                        local item = stage.mintItem(a, userId)
                        if item ~= nil then
                            table.insert(owned[userId], item)
                        end
                    end
                end
            end
            stage.sleep(random.range(11, 14))
            troubleStores(stage, { "A", "B" }, random.integer(0, 3))
            crashAtWrite(stage, a, random.integer(1, 30), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

            local function move(node: TradeTypes.Node, from: number | string, to: number | string, item: string)
                if split then
                    stage.send(node, from, to, item, 1)
                else
                    stage.move(node, from, to, item, 1)
                end
            end

            local node = a
            -- The next server takes the world (it waits for the lease of the crashed holder) and
            -- the players follow.
            local function takeOver()
                node = b
                stage.hold(b, GROUND)
                stage.held(b, GROUND, 120)
                for _, userId in USERS do
                    stage.join(b, userId)
                end
                stage.joined(b, USERS[1], 60)
                stage.sleep(random.range(11, 14))
            end
            local lying: { string } = {}
            for _ = 1, 16 do
                stage.sleep(random.range(0.5, 4))
                if node.server.status() ~= "running" then
                    takeOver()
                end
                local order = table.clone(USERS)
                for index = #order, 2, -1 do
                    local other = random.integer(1, index)
                    order[index], order[other] = order[other], order[index]
                end
                local dropper, first, second = order[1], order[2], order[3]
                local items = owned[dropper]
                if #items > 0 then
                    local item = table.remove(items, random.integer(1, #items)) or ""
                    move(node, dropper, GROUND, item)
                    table.insert(lying, item)
                    if random.chance(0.3) then
                        -- The dropper leaves with the drop in flight, and comes back later.
                        stage.leave(node, dropper)
                        stage.sleep(random.range(0, 1))
                        stage.join(node, dropper)
                    end
                    stage.sleep(random.range(0, 2))
                    -- Both reach for it at the same instant; whoever the library gives it to has it.
                    move(node, GROUND, first, item)
                    move(node, GROUND, second, item)
                    table.insert(owned[if random.chance(0.5) then first else second], item)
                end
                if node == a and random.chance(0.1) and a.server.status() == "running" then
                    -- Everybody leaves, the server holds only the world, then crashes.
                    for _, userId in USERS do
                        stage.leave(a, userId)
                    end
                    stage.sleep(random.range(0, 3))
                    a.server.crash()
                end
            end
            if node.server.status() ~= "running" then
                takeOver()
            end
            -- A player picks up what may still lie there.
            for _, item in lying do
                move(node, GROUND, USERS[random.integer(1, #USERS)], item)
            end
            stage.sleep(30)
        end,
    }
end

return createGroundStory
