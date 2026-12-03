-- The story of a save that fails in the middle of a trade: one side of the trade is saved and the
-- other is not. Before each trade one of its two records is chosen, and the next writes of that
-- record alone fail: with nothing written (Failed), written and answered with an error (Unknown),
-- refused with a throttle code, or so slow that the call gives up before the write lands (Unknown,
-- landing later). The failure hits the write that prepares the side, or the write that resolves
-- it, once the other side's prepare is in its key. Trades go between two players (one store) and
-- between a player and a world (the store of the players and the store of the worlds). Some trades
-- are followed by a shutdown or a crash of the server a moment later, and the next server takes
-- the records over.
--
-- Checked as every transaction run, after the records came back once: every trade all or nothing
-- (T2) and applied once (E2), no copy and no loss across the records of players and worlds
-- (checkCoins, checkItems), nothing pending at rest (T6). Counted (`savefail.*`): the failures
-- armed, by kind and by the write they hit.
local DataStoreTypes = require("../../fakes/DataStoreTypes")
local KuraTypes = require("../../../src/KuraTypes")
local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")

local USERS = { 1001, 1002, 1003 }
local VAULT = "vault1"
local ROUNDS = 24
local THROTTLED = "UpdateAsync request was throttled by game server limits or the request queue was full."
local KINDS = { "failed", "unknown", "throttled", "slow" }

local function createSaveFailStory(): TradeTypes.Scenario
    return {
        name = "tradeSaveFails",
        summary = "One side of a trade is saved and the writes of the other fail (Failed, Unknown, "
            .. "throttled, too slow), at its prepare or at its resolve, between two players and "
            .. "between a player and a world; some trades are followed by a shutdown or a crash.",
        proves = { "T2", "E1", "E2", "T6", "T1", "I1", "P1" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local world = stage.world
            local opened = 0
            local items: { [KuraTypes.Id]: { string } } = {}
            local function open(): TradeTypes.Node
                opened += 1
                local node = stage.node(`S{opened}`, { budget = true })
                for _, userId in USERS do
                    node.server.playerJoined(userId)
                    stage.join(node, userId)
                end
                stage.hold(node, VAULT)
                -- A crashed holder keeps the records until its hold runs out.
                stage.held(node, VAULT, 150)
                for _, userId in USERS do
                    stage.joined(node, userId, 150)
                end
                return node
            end
            local node = open()
            local ids: { KuraTypes.Id } = { USERS[1], USERS[2], USERS[3], VAULT }
            for _, id in ids do
                items[id] = {}
                node.base.core.apply(id, "Coins.mint", 300)
                for _ = 1, 2 do
                    local item = world.nextId("item")
                    if node.base.core.apply(id, "Bag.mint", { id = item }).ok then
                        table.insert(items[id], item)
                    end
                end
            end
            stage.sleep(random.range(11, 14))
            local counters = node.base.core.counters

            for _ = 1, ROUNDS do
                stage.sleep(random.range(0.5, 3))
                if node.server.status() ~= "running" then
                    node = open()
                    continue
                end
                -- The two sides: two players, or a player and the world.
                local from: KuraTypes.Id = USERS[random.integer(1, #USERS)]
                local to: KuraTypes.Id = VAULT
                if random.chance(0.5) then
                    repeat
                        to = USERS[random.integer(1, #USERS)]
                    until to ~= from
                end
                if random.chance(0.5) then
                    from, to = to, from
                end
                local victim = if random.chance(0.5) then from else to
                local store = if type(victim) == "string"
                    then TransferFormat.WORLD_STORE
                    else TransferFormat.PLAYER_STORE
                local key = if type(victim) == "string" then `w{victim}` else `u{victim}`
                local kind = KINDS[random.integer(1, #KINDS)]
                local rule: DataStoreTypes.FaultRule = {
                    kind = if kind == "unknown" then "committedError" elseif kind == "slow" then "delay" else "error",
                    op = "UpdateAsync",
                    server = node.name,
                    store = store,
                    key = key,
                    count = random.integer(1, 3),
                    seconds = if kind == "slow" then random.range(21, 30) else nil,
                    message = if kind == "throttled" then THROTTLED else nil,
                }
                -- At the prepare of the side, or at its resolve: once its first write after the
                -- start of the trade is in the key.
                local atResolve = random.chance(0.5)
                local when = if atResolve then "resolve" else "prepare"
                counters[`savefail.{kind}.{when}`] = (counters[`savefail.{kind}.{when}`] or 0) + 1
                if atResolve then
                    local stop: (() -> ())? = nil
                    stop = stage.watchWrites(node.name, function(_: number, written: string, writtenKey: string)
                        if written == store and writtenKey == key and stop ~= nil then
                            stop()
                            stop = nil
                            world.faults.add(rule)
                        end
                    end)
                else
                    world.faults.add(rule)
                end
                local owned = items[from]
                local item = if #owned > 0 and random.chance(0.7)
                    then table.remove(owned, random.integer(1, #owned))
                    else nil
                if item ~= nil then
                    table.insert(items[to], item)
                end
                stage.move(node, from, to, item, random.integer(1, 25))

                local roll = random.next()
                if roll < 0.15 then
                    stage.sleep(random.range(0, 1.5))
                    stage.shutdown(node)
                    while node.server.status() == "running" do
                        stage.sleep(0.5)
                    end
                    node = open()
                elseif roll < 0.23 then
                    stage.sleep(random.range(0, 1.5))
                    node.server.crash()
                    node = open()
                end
            end
            stage.sleep(30)
        end,
    }
end

return createSaveFailStory
