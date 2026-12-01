-- N7 and N8: players create, switch, edit and delete save slots, join two worlds and leave them,
-- hop between servers, and a server that runs a world crashes in the middle; another server takes
-- its world over. At rest, the index of every profile, the members of every world and the keys of
-- every player's own store agree (`checkRecords`).
local GameTypes = require("../../game/GameTypes")
local ScenarioTypes = require("../ScenarioTypes")
local SimFormat = require("../../sim/SimFormat")
local joinMany = require("../joinMany")

local FIRST, COUNT = 1001, 6
local SLOT_NAMES = { "1", "2", "3", "4" }
-- The world each server runs.
local WORLD_OF: { [string]: string } = { A = "plotA", B = "plotB", C = "plotB" }

local function pick(stage: ScenarioTypes.Stage, names: { string }): string?
    if #names == 0 then
        return nil
    end
    return names[stage.random.integer(1, #names)]
end

-- One move of a player on the server they are on, through the records of its library: picked by
-- the seeded source, or the one `forced` names (1 creates a slot, 7 a member record).
local function act(stage: ScenarioTypes.Stage, userId: number, server: string, forced: number?)
    local records: GameTypes.RecordsPort? = stage.platform.gameOf(server).records()
    if records == nil then
        return
    end
    local roll = forced or stage.random.integer(1, 10)
    stage.onServer(server, function()
        local slots = records.list(userId, "slot")
        if roll <= 3 then
            records.create(userId, "slot", SLOT_NAMES[stage.random.integer(1, #SLOT_NAMES)])
        elseif roll <= 5 then
            -- The player switches slots: the open ones close, another opens and changes.
            for _, name in slots do
                records.close(userId, "slot", name)
            end
            local chosen = pick(stage, slots)
            if chosen ~= nil and records.open(userId, "slot", chosen) == "ok" then
                records.edit(userId, "slot", chosen)
            end
        elseif roll == 6 then
            local chosen = pick(stage, slots)
            if chosen ~= nil then
                records.delete(userId, "slot", chosen)
            end
        elseif roll <= 8 then
            -- The player plays in the world of this server: a member record, made the first time.
            local worldId = WORLD_OF[server]
            if table.find(records.list(userId, "member"), worldId) == nil then
                records.create(userId, "member", worldId)
            elseif records.open(userId, "member", worldId) == "ok" then
                records.edit(userId, "member", worldId)
            end
        else
            local chosen = pick(stage, records.list(userId, "member"))
            if chosen ~= nil then
                records.delete(userId, "member", chosen)
            end
        end
    end)
end

local function openWorld(stage: ScenarioTypes.Stage, server: string)
    local records = stage.platform.gameOf(server).records()
    if records ~= nil then
        stage.onServer(server, function()
            records.openWorld(WORLD_OF[server])
        end)
    end
end

local scenario: ScenarioTypes.Scenario = {
    name = "slotLifecycle",
    summary = "Players create, switch and delete save slots, join two worlds and leave them, hop "
        .. "between servers, and a server running a world crashes: index, members and keys agree.",
    proves = { "N7", "N8" },
    needs = { "records" },
    lossless = false,
    run = function(stage)
        stage.server("A")
        local b = stage.server("B")
        stage.sleep(2)
        openWorld(stage, "A")
        openWorld(stage, "B")
        joinMany(stage, "A", FIRST, COUNT // 2)
        joinMany(stage, "B", FIRST + COUNT // 2, COUNT - COUNT // 2)
        local crashAt = stage.random.integer(15, 30)
        for round = 1, 45 do
            if round == crashAt then
                -- The server of a world crashes in the middle of a creation; its players come to A,
                -- and C takes the world over.
                local victim: number? = nil
                for userId = FIRST, FIRST + COUNT - 1 do
                    if stage.platform.whereIs(userId) == "B" and stage.platform.gameOf("B").isServing(userId) then
                        victim = userId
                    end
                end
                local creator = victim
                if creator ~= nil then
                    local forced = if stage.random.chance(0.5) then 1 else 7
                    stage.world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                        act(stage, creator, "B", forced)
                    end)
                    stage.sleep(stage.random.range(0, 1.5))
                end
                b.crash()
                for userId = FIRST, FIRST + COUNT - 1 do
                    if stage.platform.whereIs(userId) == "B" then
                        stage.platform.leave(userId, true)
                        stage.platform.join(userId, "A")
                    end
                end
                stage.server("C")
                stage.sleep(2)
                openWorld(stage, "C")
            end
            local userId = stage.random.integer(FIRST, FIRST + COUNT - 1)
            local server = stage.platform.whereIs(userId)
            if server == nil then
                stage.platform.join(userId, if round >= crashAt then "C" else "B")
            elseif stage.random.chance(0.1) then
                -- A hop to another server that is up.
                stage.platform.leave(userId)
                stage.sleep(stage.random.range(1, 5))
                stage.platform.join(userId, if server == "A" then (if round >= crashAt then "C" else "B") else "A")
            elseif stage.waitServed(userId, server, 60) then
                act(stage, userId, server)
            end
            stage.sleep(stage.random.range(1, 20))
        end
        -- Everyone leaves, then comes back to A: the loads finish what a crash or a shutdown left
        -- under way, an index entry, a member, or a trade the game was making (T6).
        for userId = FIRST, FIRST + COUNT - 1 do
            if stage.platform.whereIs(userId) ~= nil then
                stage.platform.leave(userId)
            end
        end
        stage.sleep(60)
        joinMany(stage, "A", FIRST, COUNT)
        stage.sleep(120)
    end,
}

return scenario
