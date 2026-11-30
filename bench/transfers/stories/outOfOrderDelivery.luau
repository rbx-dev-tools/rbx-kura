local InboxFormat = require("../../../src/modules/inbox/InboxFormat")
local StandinFormat = require("../../standin/StandinFormat")
local TransferTypes = require("../TransferTypes")
local sweepOutbox = require("../../../src/modules/inbox/sweepOutbox")

local LIMITS = {
    inboxMaxEntries = InboxFormat.INBOX_MAX_ENTRIES,
    inboxMaxPerSender = InboxFormat.INBOX_MAX_PER_SENDER,
    outboxMaxEntries = InboxFormat.OUTBOX_MAX_ENTRIES,
}

local scenario: TransferTypes.Scenario = {
    name = "outOfOrderDelivery",
    summary = "A sends a run of letters and gifts to B while most deposits into B's key fail, some after landing; B comes and goes, A leaves mid-way, a sweeper and then A's next server finish the job.",
    proves = { "T3", "E2" },
    run = function(stage)
        local world = stage.world
        local a = stage.node("A")
        local b = stage.node("B")
        local c = stage.node("C")
        stage.join(a, 1001)
        stage.joined(a, 1001, 30)
        stage.mint(a, 1001, 2000)
        stage.sleep(stage.random.range(11, 14))

        -- Deposits into B's key: half fail before the write, a fifth land and raise. A try that
        -- failed leaves its entry behind while the next ones queue up after it.
        local heals = {
            world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                store = StandinFormat.PLAYER_STORE,
                key = "u1002",
                chance = 0.5,
            }),
            world.faults.add({
                kind = "committedError",
                op = "UpdateAsync",
                store = StandinFormat.PLAYER_STORE,
                key = "u1002",
                chance = 0.2,
            }),
        }
        local onB = stage.random.chance(0.5)
        if onB then
            stage.join(b, 1002)
        end
        for index = 1, stage.random.integer(8, 14) do
            if stage.random.chance(0.7) then
                stage.letter(a, 1001, 1002)
            else
                stage.gift(a, 1001, 1002, stage.random.integer(1, 30))
            end
            stage.sleep(stage.random.range(0, 3))
            if index == 5 and onB then
                stage.leave(b, 1002)
            end
        end

        -- A leaves with entries still in its outbox; a sweeper is then given its key, twice,
        -- while the deposits still fail. It must stop each time at the first that does not land.
        stage.sleep(stage.random.range(0, 6))
        stage.leave(a, 1001)
        stage.sleep(stage.random.range(3, 10))
        local swept = 0
        for _ = 1, 2 do
            c.server.spawn(function()
                sweepOutbox(
                    c.standin.services,
                    c.standin.host.locate,
                    LIMITS,
                    { store = StandinFormat.PLAYER_STORE, key = "u1001" }
                )
                swept += 1
            end)
            stage.sleep(stage.random.range(0, 2))
        end
        while swept < 2 do
            stage.sleep(1)
        end

        -- A comes back elsewhere and delivers what is left, B too.
        stage.join(c, 1001)
        stage.join(b, 1002)
        stage.sleep(stage.random.range(30, 90))
        for _, heal in heals do
            heal()
        end
        stage.sleep(30)
    end,
}

return scenario
