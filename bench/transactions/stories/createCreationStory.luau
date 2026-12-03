-- The story of a world and its index (`docs/transactions.md`, "A world and its index"): players
-- create worlds, each an entry in the player's record and a new world record, while their server
-- crashes at a random write (any step of a creation, over the seeds), writes fail or land with an
-- Unknown answer, players leave in the middle of a creation, and the next server finishes what
-- was pending when the players load there. `split` puts players and worlds in two instances of
-- each server, one group of the transactions module (design 36), otherwise in one: either way one
-- transaction for the index and the world; the naive form of `split` writes the index, then the
-- world. At rest every "ready" entry points to a world created for its owner, every created world
-- is listed once, and no entry is left "creating" (checkRealms).
local SimFormat = require("../../sim/SimFormat")
local TradeTypes = require("../TradeTypes")
local crashAtWrite = require("../crashAtWrite")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002, 1003, 1004 }

local function createCreationStory(split: boolean): TradeTypes.Scenario
    return {
        name = if split then "worldCreationSplit" else "worldCreation",
        summary = if split
            then "Players create worlds on servers that keep players and worlds in two instances "
                .. "of one group (one transaction across them for the index and the world); the server "
                .. "crashes at a random write, writes fail or land with an Unknown answer, players leave "
                .. "mid-creation; the next server resolves what was pending."
            else "Players create worlds on servers that keep players and worlds in one instance "
                .. "(one transaction for the index and the world); the server crashes at a random "
                .. "write, writes fail or land with an Unknown answer, players leave mid-creation.",
        proves = { "T4", "T2", "P1", "T6" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local options: TradeTypes.NodeOptions = { split = split }
            local a, b = stage.node("A", options), stage.node("B", options)
            for _, userId in USERS do
                stage.join(a, userId)
            end
            for _, userId in USERS do
                stage.joined(a, userId, 30)
            end
            stage.sleep(random.range(11, 14))
            troubleStores(stage, { "A", "B" }, random.integer(1, 4))
            -- A creation is three to six writes; the crash falls anywhere in the first ones.
            crashAtWrite(stage, a, random.integer(1, 14), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

            local at: { [number]: TradeTypes.Node } = {}
            -- A player arrives on a server: the load, then what the game runs once it is loaded,
            -- the creations the index lists as pending.
            local function arrive(node: TradeTypes.Node, userId: number)
                at[userId] = node
                stage.join(node, userId)
                stage.world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                    if stage.joined(node, userId, 120) then
                        stage.resume(node, userId)
                    end
                end)
            end
            for _, userId in USERS do
                at[userId] = a
            end
            local elapsed = 0
            while elapsed < 120 do
                local wait = random.range(0.1, 3)
                stage.sleep(wait)
                elapsed += wait
                local userId = USERS[random.integer(1, #USERS)]
                local node = at[userId]
                local roll = random.next()
                if roll < 0.6 then
                    stage.create(node, userId)
                elseif roll < 0.75 then
                    -- Leaves at once, or a moment after a creation of its own.
                    if random.chance(0.5) then
                        stage.create(node, userId)
                        stage.sleep(random.range(0, 0.3))
                    end
                    stage.leave(node, userId)
                    arrive(if random.chance(0.5) then a else b, userId)
                elseif roll < 0.85 and a.server.status() == "running" and random.chance(0.2) then
                    a.server.crash()
                end
                -- The players of a server that stopped come back on the other one.
                if a.server.status() ~= "running" then
                    for _, other in USERS do
                        if at[other] == a then
                            arrive(b, other)
                        end
                    end
                end
            end
            if random.chance(0.3) then
                stage.shutdown(b)
            end
            stage.sleep(30)
        end,
    }
end

return createCreationStory
