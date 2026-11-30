local TransferTypes = require("../TransferTypes")

local SENDERS = { 1001, 1002, 1003, 1004, 1005 }

local scenario: TransferTypes.Scenario = {
    name = "inboxFlood",
    summary = "Five players flood one absent player with gifts and letters, past the quota of the inbox, of one sender and of an outbox; the target then comes back and everything accepted arrives.",
    proves = { "T3", "E6" },
    -- Small quotas, so a handful of players reach all three.
    limits = { inboxMaxEntries = 6, inboxMaxPerSender = 2, outboxMaxEntries = 4 },
    run = function(stage)
        local nodes = { stage.node("A"), stage.node("B") }
        local home: { [number]: TransferTypes.Node } = {}
        for index, userId in SENDERS do
            home[userId] = nodes[index % 2 + 1]
            stage.join(home[userId], userId)
        end
        for _, userId in SENDERS do
            stage.joined(home[userId], userId, 30)
            stage.mint(home[userId], userId, 1000)
        end
        stage.sleep(stage.random.range(11, 14))

        -- 2000 has never played: the first deposit creates its record, with no owner.
        for _ = 1, stage.random.integer(30, 45) do
            local userId = SENDERS[stage.random.integer(1, #SENDERS)]
            if stage.random.chance(0.6) then
                stage.gift(home[userId], userId, 2000, stage.random.integer(1, 20))
            else
                stage.letter(home[userId], userId, 2000)
            end
            stage.sleep(stage.random.range(0, 2))
        end
        stage.sleep(stage.random.range(5, 30))

        -- The target arrives on one of the two servers and is credited as the inbox refills.
        local target = nodes[stage.random.integer(1, 2)]
        stage.join(target, 2000)
        stage.joined(target, 2000, 30)
        stage.sleep(stage.random.range(120, 200))
    end,
}

return scenario
