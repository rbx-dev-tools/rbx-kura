local InboxFormat = require("../../../src/modules/inbox/InboxFormat")
local StandinFormat = require("../../standin/StandinFormat")
local TransferTypes = require("../TransferTypes")
local deposit = require("../../../src/modules/inbox/deposit")
local readStored = require("../readStored")

local LIMITS = {
    inboxMaxEntries = InboxFormat.INBOX_MAX_ENTRIES,
    inboxMaxPerSender = InboxFormat.INBOX_MAX_PER_SENDER,
    outboxMaxEntries = InboxFormat.OUTBOX_MAX_ENTRIES,
}

local scenario: TransferTypes.Scenario = {
    name = "lateRedelivery",
    summary = "A deposit lands but its call raises and the sender's server dies; the target consumes the gift; hours later the sender comes back and delivers again, and a late copy of the deposit is replayed.",
    proves = { "E2", "T3" },
    run = function(stage)
        local world = stage.world
        local a = stage.node("A")
        local b = stage.node("B")
        stage.join(a, 1001)
        stage.joined(a, 1001, 30)
        stage.mint(a, 1001, 500)
        stage.sleep(stage.random.range(11, 15))

        -- Every deposit A's server makes into B's key lands and raises: A never learns.
        local heal = world.faults.add({
            kind = "committedError",
            op = "UpdateAsync",
            server = "A",
            store = StandinFormat.PLAYER_STORE,
            key = "u1002",
        })
        for _ = 1, stage.random.integer(1, 3) do
            stage.gift(a, 1001, 1002, stage.random.integer(1, 50))
            stage.letter(a, 1001, 1002)
        end
        stage.sleep(stage.random.range(1, 12))
        -- What A still believes undelivered, as its key holds it: the copies replayed later.
        local copies = {}
        for _, one in readStored(world, {}) do
            if one.name == "player/u1001" then
                for _, entry in one.outbox do
                    table.insert(copies, entry)
                end
            end
        end
        a.server.crash()
        heal()

        -- The target comes, is credited, plays, and goes.
        stage.join(b, 1002)
        stage.joined(b, 1002, 30)
        stage.sleep(stage.random.range(15, 40))
        stage.leave(b, 1002)

        -- A long time after, the sender comes back on another server.
        stage.sleep(stage.random.range(3600, 6 * 3600))
        local c = stage.node("C")
        stage.join(c, 1001)
        stage.joined(c, 1001, 60)
        stage.sleep(stage.random.range(20, 60))

        -- And a copy of each old deposit arrives once more, from a server that holds neither.
        local d = stage.node("D")
        local replayed = false
        d.server.spawn(function()
            for _, entry in copies do
                deposit(d.standin.services, { store = StandinFormat.PLAYER_STORE, key = "u1002" }, entry, LIMITS)
            end
            replayed = true
        end)
        while not replayed do
            stage.sleep(1)
        end
        stage.sleep(5)
    end,
}

return scenario
