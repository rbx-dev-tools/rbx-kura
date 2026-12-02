local TransferFormat = require("../TransferFormat")
local TransferTypes = require("../TransferTypes")

local PLAYERS = { 1001, 1002, 1003, 1004, 1005, 1006 }
-- 2001 and 2002 never play: they only receive.
local ABSENT = { 2001, 2002 }

local scenario: TransferTypes.Scenario = {
    name = "transferSoup",
    summary = "Ten minutes of everything: six players on three servers give coins, items and letters, drop and pick up, and change server, while writes fail, one server freezes for a minute and one crashes.",
    proves = { "T1", "T3", "E2", "I1" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local nodes: { TransferTypes.Node } = { stage.node("A"), stage.node("B"), stage.node("C") }
        local home: { [number]: TransferTypes.Node } = {}
        local bags: { [number]: { string } } = {}
        -- By server name: a table keyed by the node would compare its generic calls (old solver).
        local ground: { [string]: { string } } = {}
        for _, node in nodes do
            ground[node.name] = {}
        end
        for _, userId in PLAYERS do
            home[userId] = nodes[random.integer(1, #nodes)]
            bags[userId] = {}
            stage.join(home[userId], userId)
        end
        stage.sleep(5)

        local heals = {
            world.faults.add({ kind = "error", op = "UpdateAsync", store = TransferFormat.PLAYER_STORE, chance = 0.1 }),
            world.faults.add({
                kind = "committedError",
                op = "UpdateAsync",
                store = TransferFormat.PLAYER_STORE,
                chance = 0.05,
            }),
        }
        local frozenAt, crashAt = random.range(100, 300), random.range(350, 500)
        local frozen: TransferTypes.Node? = nil
        local started = world.scheduler.now()

        while world.scheduler.now() - started < 600 do
            stage.sleep(random.range(0.2, 2))
            local elapsed = world.scheduler.now() - started
            if frozen == nil and elapsed >= frozenAt then
                frozenAt = math.huge
                local chosen = nodes[random.integer(1, #nodes)]
                frozen = chosen
                chosen.server.freeze()
                world.scheduler.spawn("director", function()
                    world.sleep(random.range(40, 90))
                    chosen.server.thaw()
                    frozen = nil
                end)
            elseif elapsed >= crashAt then
                crashAt = math.huge
                nodes[random.integer(1, #nodes)].server.crash()
            end

            local userId = PLAYERS[random.integer(1, #PLAYERS)]
            local node = home[userId]
            local other = PLAYERS[random.integer(1, #PLAYERS)]
            local draw = random.next()
            if node.server.status() ~= "running" or draw < 0.06 then
                -- The player leaves a server that died or froze, or just moves on.
                stage.leave(node, userId)
                home[userId] = nodes[random.integer(1, #nodes)]
                stage.join(home[userId], userId)
            elseif draw < 0.2 then
                stage.mint(node, userId, random.integer(10, 100))
            elseif draw < 0.45 and other ~= userId then
                stage.gift(node, userId, other, random.integer(1, 30))
            elseif draw < 0.55 then
                stage.gift(node, userId, ABSENT[random.integer(1, #ABSENT)], random.integer(1, 30))
            elseif draw < 0.7 and other ~= userId then
                stage.letter(node, userId, other)
            elseif draw < 0.78 then
                local item = stage.mintItem(node, userId)
                if item ~= nil then
                    table.insert(bags[userId], item)
                end
            elseif draw < 0.86 and other ~= userId and #bags[userId] > 0 then
                -- The story does not follow who holds what: a hand-over of an item that moved
                -- on is refused by its debit, which is part of what is tried.
                local item = table.remove(bags[userId], random.integer(1, #bags[userId]))
                if item ~= nil then
                    stage.hand(node, userId, other, item)
                    table.insert(bags[other], item)
                end
            elseif draw < 0.93 and #bags[userId] > 0 then
                local item = bags[userId][random.integer(1, #bags[userId])]
                if stage.drop(node, userId, item) then
                    table.insert(ground[node.name], item)
                end
            elseif #ground[node.name] > 0 then
                local item = table.remove(ground[node.name], random.integer(1, #ground[node.name]))
                if item ~= nil then
                    stage.pickUp(node, userId, item)
                    table.insert(bags[userId], item)
                end
            end
        end
        for _, heal in heals do
            heal()
        end
        stage.sleep(20)
    end,
}

return scenario
