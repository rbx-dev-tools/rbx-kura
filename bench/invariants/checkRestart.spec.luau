-- E8 on histories made by hand: what a server writes when its restart is announced and as the
-- announced time nears, and that it releases nothing before the restart really comes.
local InvariantFormat = require("./InvariantFormat")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")

local USER = 1001
local LEAD = InvariantFormat.RESTART_SAVE_LEAD_SECONDS

type Story = {
    -- How long ahead the restart is announced; nil for a close nobody announced.
    notice: number?,
    -- Whether the server writes the record at the announcement, and as the time nears.
    first: boolean,
    second: boolean,
    -- What the player does between the two: stays, leaves for B, or stays while B takes the record.
    between: "stays" | "leaves" | "released",
}

return function(spec: SpecTypes.Spec)
    -- The naive adapter keeps no lock in the key: the holder is the last server that loaded.
    local naive = adapterFactories.naive()

    local function event(kind: string, server: string, amount: number?): SimTypes.EventFields
        return { kind = kind, server = server, user = if kind == "restartAnnounced" then nil else USER, amount = amount }
    end

    -- A player loaded on A, a restart of A announced, and the close five minutes after its time.
    local function restart(story: Story)
        return checkSynthetic(naive, false, function(world)
            local store = world.addServer("A").getDataStore(naive.store)
            world.history.record(event("loaded", "A"))
            world.sleep(60)
            local notice = story.notice
            if notice ~= nil then
                world.history.record(event("restartAnnounced", "A", notice))
            end
            if story.first then
                store:SetAsync(naive.keyOf(USER), { rev = 1 })
            end
            local wait = (notice or 600) - LEAD
            if wait > 0 then
                world.sleep(wait / 2)
                if story.between == "leaves" then
                    world.history.record(event("leave", "A"))
                end
                if story.between ~= "stays" then
                    world.history.record(event("loaded", "B"))
                end
                world.sleep(wait / 2)
                if story.second then
                    store:SetAsync(naive.keyOf(USER), { rev = 2 })
                end
            end
            world.sleep(LEAD + 300)
            world.history.record(event("shutdownStart", "A"))
        end)
    end

    spec.test("a record saved at the announcement and as the time nears, and held, breaches nothing", function(expect)
        expect.equal(
            countViolations(restart({ notice = 600, first = true, second = true, between = "stays" }), "E8"),
            0
        )
    end)

    spec.test("a record not saved when the restart is announced breaches E8", function(expect)
        local report = restart({ notice = 600, first = false, second = true, between = "stays" })
        expect.equal(countViolations(report, "E8", "not saved when the restart was announced"), 1)
        expect.equal(countViolations(report, "E8"), 1)
    end)

    spec.test("a record not saved again as the announced time nears breaches E8", function(expect)
        local report = restart({ notice = 600, first = true, second = false, between = "stays" })
        expect.equal(countViolations(report, "E8", "not saved again"), 1)
        expect.equal(countViolations(report, "E8"), 1)
    end)

    spec.test("a record released before the restart while its player stayed breaches E8", function(expect)
        local report = restart({ notice = 600, first = true, second = false, between = "released" })
        expect.equal(countViolations(report, "E8", "released a record before its announced restart"), 1)
        expect.equal(countViolations(report, "E8"), 1, "and a record no longer held is not asked for a save")
    end)

    spec.test("a record its player took to another server breaches nothing", function(expect)
        expect.equal(
            countViolations(restart({ notice = 600, first = true, second = false, between = "leaves" }), "E8"),
            0
        )
    end)

    spec.test("a notice shorter than the lead asks for the first save only", function(expect)
        expect.equal(
            countViolations(restart({ notice = LEAD / 2, first = true, second = false, between = "stays" }), "E8"),
            0
        )
        local unsaved = restart({ notice = LEAD / 2, first = false, second = false, between = "stays" })
        expect.equal(countViolations(unsaved, "E8", "not saved when the restart was announced"), 1)
    end)

    -- One record on A, whose only write near the announcement is called `offset` seconds after it
    -- (before it when negative) and lands two seconds after its call.
    local function savedAround(offset: number)
        return checkSynthetic(naive, false, function(world)
            world.faults.latency.min, world.faults.latency.max = 2, 2
            local server = world.addServer("A")
            local store = server.getDataStore(naive.store)
            world.history.record(event("loaded", "A"))
            world.sleep(60)
            if offset < 0 then
                server.spawn(function()
                    store:SetAsync(naive.keyOf(USER), { rev = 1 })
                end)
                world.sleep(-offset)
                world.history.record(event("restartAnnounced", "A", LEAD / 2))
            else
                world.history.record(event("restartAnnounced", "A", LEAD / 2))
                world.sleep(offset)
                server.spawn(function()
                    store:SetAsync(naive.keyOf(USER), { rev = 1 })
                end)
            end
            world.sleep(LEAD + 60)
            world.history.record(event("shutdownStart", "A"))
        end)
    end

    spec.test("a periodic save in flight at the announcement is not the save of the restart", function(expect)
        expect.equal(countViolations(savedAround(-0.5), "E8", "not saved when the restart was announced"), 1)
    end)

    spec.test("a save called once the one in flight is back is the save of the restart", function(expect)
        expect.equal(countViolations(savedAround(3), "E8"), 0, "called 3 s after")
        expect.equal(countViolations(savedAround(5), "E8"), 1, "called 5 s after")
    end)

    spec.test("a close nobody announced is not judged by E8", function(expect)
        expect.equal(
            countViolations(restart({ notice = nil, first = false, second = false, between = "stays" }), "E8"),
            0
        )
    end)

    -- One record on A, a write of which is in flight at the announcement: called half a second
    -- before it, held up three seconds more on its way (an UpdateAsync that met another write and
    -- ran again takes as long), it lands 3.5 s after the announcement and is back a second later.
    -- The save of the restart waited for it in the lane, and is called `pause` seconds after it.
    local function queuedBehind(pause: number)
        return checkSynthetic(naive, false, function(world)
            world.faults.latency.min, world.faults.latency.max = 2, 2
            world.faults.add({ kind = "delay", op = "SetAsync", seconds = 3, count = 1 })
            local server = world.addServer("A")
            local store = server.getDataStore(naive.store)
            world.history.record(event("loaded", "A"))
            world.sleep(60)
            server.spawn(function()
                store:SetAsync(naive.keyOf(USER), { rev = 1 })
                world.sleep(pause)
                store:SetAsync(naive.keyOf(USER), { rev = 2 })
            end)
            world.sleep(0.5)
            world.history.record(event("restartAnnounced", "A", LEAD / 2))
            world.sleep(LEAD + 60)
            world.history.record(event("shutdownStart", "A"))
        end)
    end

    spec.test("a save queued behind one in flight is judged from the landing of that one", function(expect)
        expect.equal(countViolations(queuedBehind(0), "E8"), 0, "called as the one in flight came back, 4.5 s after")
        expect.equal(countViolations(queuedBehind(3.5), "E8"), 1, "called 8 s after, 4.5 s after it landed")
    end)
end
