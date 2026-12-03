-- The story of a death drop (`docs/transactions.md`, "What a trade costs"): a player dies and their
-- whole inventory, forty items or more, falls to the ground of the world in ONE transaction across
-- the players instance and the worlds instance of the server (design 36), whatever the number of
-- items. The killer reaches first, then one or two others race them for each item; the dead
-- player rage quits or respawns and joins the race. After a timer what still lies there despawns:
-- a declared destruction (`Bag.despawn`, the item stays in the world record marked "despawned"),
-- never a silent loss.
--
-- Faults: the server crashes right after the death, during the pick-ups, or with nobody left;
-- Unknown answers; the next server takes the world and the pick-ups go on there. Checked: each item
-- is in exactly one place (an inventory, the ground, or despawned), coins likewise; the death is
-- one trade (one coins leg, all or nothing).
local TradeTypes = require("../TradeTypes")
local awaitTrade = require("../awaitTrade")
local crashAtWrite = require("../crashAtWrite")
local itemsHeld = require("../itemsHeld")
local troubleStores = require("../troubleStores")

local VICTIM, KILLER, THIRD = 1001, 1002, 1003
local GROUND = "arena1"
-- Seconds after the death before what lies on the ground despawns.
local DESPAWN_SECONDS = 40

local deathDrop: TradeTypes.Scenario = {
    name = "deathDrop",
    summary = "A player dies and 40 to 48 items fall to the ground in one transaction across two "
        .. "instances of one group; the killer and one or two others race for them, the dead player "
        .. "rage quits or respawns; crash right after the death, during pick-ups or with nobody left, "
        .. "Unknown answers; what lies there after a timer despawns, declared.",
    proves = { "T2", "T1", "I1", "E2", "T6" },
    patterns = {},
    run = function(stage)
        local random = stage.random
        local options: TradeTypes.NodeOptions = { split = true }
        local a, b = stage.node("A", options), stage.node("B", options)
        local racers: { number } = if random.chance(0.5) then { KILLER, THIRD } else { KILLER }
        local everyone: { number } = { VICTIM, table.unpack(racers) }
        stage.hold(a, GROUND)
        stage.held(a, GROUND, 30)
        for _, userId in everyone do
            stage.join(a, userId)
        end
        local inventory: { string } = {}
        for _, userId in everyone do
            if stage.joined(a, userId, 30) then
                stage.mint(a, userId, 200)
            end
        end
        for _ = 1, random.integer(40, 48) do
            local item = stage.mintItem(a, VICTIM)
            if item ~= nil then
                table.insert(inventory, item)
            end
        end
        stage.sleep(random.range(11, 14))
        troubleStores(stage, { "A", "B" }, random.integer(0, 3))
        local fault = random.integer(1, 3)
        if fault == 2 then
            -- During the pick-ups: a random write after the death.
            crashAtWrite(stage, a, random.integer(3, 40), if random.chance(0.5) then 0 else random.range(0.02, 0.5))
        end

        -- The death: the whole inventory to the ground, one transaction.
        local legs: { TradeTypes.ItemLeg } = {}
        for _, item in inventory do
            table.insert(legs, { from = VICTIM, to = GROUND, item = item })
        end
        local death = stage.bundle(a, legs, VICTIM, GROUND, 1)
        if fault == 1 then
            -- Right after the death, before or after its writes landed.
            stage.sleep(random.range(0, 0.5))
            a.server.crash()
        else
            awaitTrade(stage, death, 10)
        end

        local node = a
        local function takeOver()
            node = b
            stage.hold(b, GROUND)
            stage.held(b, GROUND, 120)
            for _, userId in everyone do
                stage.join(b, userId)
            end
            for _, userId in everyone do
                stage.joined(b, userId, 60)
            end
            stage.sleep(random.range(3, 8))
        end
        local pickers: { number } = table.clone(racers)
        local clock = 0
        while clock < DESPAWN_SECONDS do
            local wait = random.range(0.2, 1.5)
            stage.sleep(wait)
            clock += wait
            if node.server.status() ~= "running" then
                takeOver()
            end
            -- The killer first, then the others, for the same item; the next round reads the
            -- ground once these are settled.
            local lying = itemsHeld(node, GROUND)
            if #lying > 0 then
                local item = lying[random.integer(1, #lying)]
                local started: { TradeTypes.Trade } = {}
                for _, userId in pickers do
                    local trade = stage.bundle(node, { { from = GROUND, to = userId, item = item } }, userId, GROUND, 1)
                    if trade ~= nil then
                        table.insert(started, trade)
                    end
                    stage.sleep(random.range(0, 0.05))
                end
                for _, trade in started do
                    awaitTrade(stage, trade, 10)
                end
            end
            local roll = random.next()
            if roll < 0.04 and table.find(pickers, VICTIM) == nil then
                -- The dead player respawns and joins the race, or rage quits for good.
                if random.chance(0.5) then
                    table.insert(pickers, VICTIM)
                else
                    stage.leave(node, VICTIM)
                end
            elseif roll < 0.07 and fault == 3 and node == a then
                -- Everybody leaves with pick-ups in flight; the server holds only the world, then
                -- crashes with nobody left.
                for _, userId in everyone do
                    stage.leave(a, userId)
                end
                stage.sleep(random.range(0, 3))
                a.server.crash()
            end
        end
        if node.server.status() ~= "running" then
            takeOver()
        end
        -- The timer: what still lies there despawns, declared. An item a pick-up holds reserved is
        -- refused and despawns on the next pass.
        for _ = 1, 3 do
            for _, item in inventory do
                stage.despawn(node, GROUND, item)
            end
            stage.sleep(5)
        end
        stage.sleep(30)
    end,
}

return deathDrop
