-- The story of a server that holds more records than its shutdown can write: one world record per
-- region (`records` of them) with `players` players on it, the budget read as on Roblox (60 + 40 x
-- players writes a minute for the server, a queue of 30, 300 + 20 x players a minute for the
-- experience), some writes throttled on top. Players move coins and items into regions and out,
-- regions move them between each other, and plain progress (the realm counter of a region) goes
-- on. Then the server shuts down with moves in flight: BindToClose has 30 s and a budget that
-- cannot release every record. The next server takes every region.
--
-- `quiet` leaves the injected faults out (the scenarios named `capacity<records>x<players>`): what
-- the budget alone allows, for the rule of `docs/guides/recipes.md` ("How many records a server
-- can hold").
-- `renewSeconds` is the renewal period of both servers (the default when nil), for the rule at a
-- longer period.
--
-- Measured, as counters of the run (`.max` the largest over the seeds, the others summed):
--
--   load.seconds.max           how long the first server took to hold every region
--   shutdown.records           records held when the shutdown began
--   shutdown.value             of them, with a value change since their key or a trade unsettled
--   shutdown.valueLeft         of those, not released by the shutdown (their last save stands)
--   shutdown.progressOnly      with only progress changed; shutdown.progressLeft not released
--   shutdown.clean             with nothing changed; shutdown.cleanReleased released
--   shutdown.inversions        records with value left while a record with no value change was
--                              released: what a shutdown that saves value first would not do
--   shutdown.progressLost      progress steps lost, summed over the records left
--   shutdown.seconds.max       how long BindToClose ran; shutdown.killed when it reached 30 s
--   next.wait.max              how long the next server waited for its slowest region
--   next.waitSum, next.held    the sum of its waits and the regions it held, for a mean
--
-- Checked as every transaction run: no copy, no loss across the records of players and regions
-- (checkCoins, checkItems), every trade all or nothing (T2), nothing pending at rest.
local KuraTypes = require("../../../src/KuraTypes")
local SimFormat = require("../../sim/SimFormat")
local TradeTypes = require("../TradeTypes")
local TransferGameTypes = require("../../transfers/TransferGameTypes")
local markRecords = require("../markRecords")
local readTrades = require("../readTrades")
local shaped = require("../../transfers/shaped")

local REALM: TransferGameTypes.Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }
local PLAY_SECONDS = 120
local THROTTLED = "UpdateAsync request was throttled by game server limits or the request queue was full."
local EXPERIENCE = "UpdateAsync request was throttled by experience limits."

local function createBudgetStory(
    records: number,
    players: number,
    quiet: boolean?,
    renewSeconds: number?
): TradeTypes.Scenario
    local nodeOptions: TradeTypes.NodeOptions = { budget = true, renewSeconds = renewSeconds }
    local period = if renewSeconds then `r{renewSeconds}` else ""
    return {
        name = if quiet then `capacity{records}x{players}{period}` else `shutdownBudget{records}x{players}{period}`,
        summary = `A server holds {records} region records and {players} players under the budget of `
            .. "Roblox, with writes throttled; value moves and progress go on, then BindToClose "
            .. "cannot release everything; the next server takes every region.",
        proves = { "E4", "E3", "T2", "T1", "I1", "P1" },
        patterns = {},
        run = function(stage)
            local random = stage.random
            local world = stage.world
            local a = stage.node("A", nodeOptions)
            local counters = a.base.core.counters
            local regions: { string } = {}
            for index = 1, records do
                table.insert(regions, `r{index}`)
                stage.hold(a, `r{index}`)
            end
            local users: { number } = {}
            for index = 1, players do
                local userId = 1000 + index
                table.insert(users, userId)
                a.server.playerJoined(userId)
                stage.join(a, userId)
            end
            local started = world.scheduler.now()
            local held: { string } = {}
            for _, region in regions do
                if stage.held(a, region, 600 - (world.scheduler.now() - started)) then
                    table.insert(held, region)
                end
            end
            for _, userId in users do
                stage.joined(a, userId, 30)
            end
            counters["load.seconds.max"] = world.scheduler.now() - started
            counters["load.unheld"] = records - #held

            -- What each record holds, as far as the script knows; the library refuses what is not so.
            local items: { [KuraTypes.Id]: { string } } = {}
            local all: { KuraTypes.Id } = {}
            for _, region in held do
                table.insert(all, region)
            end
            for _, userId in users do
                if a.base.sessions[userId] ~= nil then
                    table.insert(all, userId)
                end
            end
            for _, id in all do
                items[id] = {}
                a.base.core.apply(id, "Coins.mint", 200)
                local item = world.nextId("item")
                if a.base.core.apply(id, "Bag.mint", { id = item }).ok then
                    table.insert(items[id], item)
                end
            end
            if #all < 2 then
                return
            end
            stage.sleep(random.range(11, 14))
            if not quiet then
                world.faults.add({
                    kind = "error",
                    op = "UpdateAsync",
                    server = "A",
                    chance = random.range(0.05, 0.2),
                    count = random.integer(5, 40),
                    message = THROTTLED,
                })
                world.faults.add({
                    kind = "committedError",
                    op = "UpdateAsync",
                    server = "A",
                    chance = random.range(0.02, 0.1),
                    count = random.integer(1, 10),
                })
            end

            local function pick(): KuraTypes.Id
                return all[random.integer(1, #all)]
            end
            local function move()
                local from, to = pick(), pick()
                if from == to then
                    return
                end
                local owned = items[from]
                local item = if #owned > 0 and random.chance(0.5)
                    then table.remove(owned, random.integer(1, #owned))
                    else nil
                if item ~= nil then
                    table.insert(items[to], item)
                end
                stage.move(a, from, to, item, random.integer(1, 20))
            end
            local function progress()
                local region = held[random.integer(1, #held)]
                local data = a.base.core.read(region, "realm")
                if data ~= nil then
                    local realm = shaped(REALM, data)
                    a.base.core.apply(region, "Realm.adopt", {
                        worlds = realm.worlds,
                        next = realm.next + 1,
                        owner = realm.owner,
                        founded = realm.founded,
                    })
                end
            end
            local elapsed = 0
            while elapsed < PLAY_SECONDS and a.server.status() == "running" do
                local wait = random.range(0.05, 0.6)
                stage.sleep(wait)
                elapsed += wait
                if random.chance(0.35) then
                    move()
                else
                    for _ = 1, random.integer(1, 4) do
                        progress()
                    end
                end
            end

            -- The shutdown, with moves in flight and writes throttled by the experience.
            for _ = 1, random.integer(1, 5) do
                move()
            end
            stage.sleep(random.range(0, 0.5))
            if not quiet then
                world.faults.add({
                    kind = "error",
                    op = "UpdateAsync",
                    server = "A",
                    chance = random.range(0.05, 0.3),
                    count = random.integer(1, 20),
                    message = EXPERIENCE,
                })
            end
            local marks = markRecords(stage, a, all)
            local closing = world.scheduler.now()
            stage.shutdown(a)
            while a.server.status() == "running" do
                stage.sleep(SimFormat.FRAME_SECONDS)
            end
            local seconds = world.scheduler.now() - closing
            counters["shutdown.seconds.max"] = seconds
            counters["shutdown.killed"] = if seconds >= SimFormat.BIND_TO_CLOSE_SECONDS then 1 else 0

            local stored: { [string]: TradeTypes.Stored } = {}
            for _, one in readTrades(world, {}) do
                stored[one.name] = one
            end
            local counts: { [string]: number } = {}
            local function count(name: string, amount: number)
                counts[name] = (counts[name] or 0) + amount
            end
            for name, mark in marks do
                local key = stored[name]
                local released = key ~= nil and key.record.meta.owner.sessionId == nil
                count("shutdown.records", 1)
                count("shutdown.released", if released then 1 else 0)
                if mark.value then
                    count("shutdown.value", 1)
                    count("shutdown.valueLeft", if released then 0 else 1)
                elseif mark.progress then
                    count("shutdown.progressOnly", 1)
                    count("shutdown.progressLeft", if released then 0 else 1)
                    count("shutdown.plainReleased", if released then 1 else 0)
                else
                    count("shutdown.clean", 1)
                    count("shutdown.cleanReleased", if released then 1 else 0)
                    count("shutdown.plainReleased", if released then 1 else 0)
                end
                if not released and key ~= nil then
                    local storedNext = if key.record.data.realm ~= nil
                        then shaped(REALM, key.record.data.realm).next
                        else 0
                    count("shutdown.progressLost", math.max(mark.next - storedNext, 0))
                end
            end
            if (counts["shutdown.plainReleased"] or 0) > 0 then
                count("shutdown.inversions", counts["shutdown.valueLeft"] or 0)
            end
            for name, amount in counts do
                counters[name] = amount
            end

            -- The next server takes every region, and the players follow.
            local b = stage.node("B", nodeOptions)
            for _, userId in users do
                b.server.playerJoined(userId)
                stage.join(b, userId)
            end
            for _, region in held do
                stage.hold(b, region)
            end
            local opened = world.scheduler.now()
            local waits: { [string]: number } = {}
            local waiting = #held
            while waiting > 0 and world.scheduler.now() - opened < 600 do
                stage.sleep(1)
                for _, region in held do
                    if waits[region] == nil and b.worlds[region] ~= nil then
                        waits[region] = world.scheduler.now() - opened
                        waiting -= 1
                    end
                end
            end
            local longest, sum, taken = 0, 0, 0
            for _, wait in waits do
                longest = math.max(longest, wait)
                sum += wait
                taken += 1
            end
            b.base.core.counters["next.wait.max"] = longest
            b.base.core.counters["next.waitSum"] = sum
            b.base.core.counters["next.held"] = taken
            b.base.core.counters["next.unheld"] = #held - taken
            stage.sleep(5)
        end,
    }
end

return createBudgetStory
