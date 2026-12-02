local InboxTypes = require("./InboxTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransferFormat = require("../../bench/transfers/TransferFormat")
local deposit = require("./deposit")
local findStored = require("../../bench/transfers/findStored")
local limitsOf = require("./limitsOf")
local runOnStage = require("../../bench/transfers/runOnStage")
local sweepOutboxAsync = require("./sweepOutbox")

local SOURCE, TARGET = "player/u1001", "player/u1002"
local PLACE: NamingTypes.Name = { store = TransferFormat.PLAYER_STORE, key = "u1002" }
local LIMITS: InboxTypes.Limits = limitsOf({ inboxMaxEntries = 3, inboxMaxPerSender = 2 })

local function entry(seq: number, from: string?): InboxTypes.Delivery
    return {
        from = from or SOURCE,
        to = TARGET,
        seq = seq,
        operation = "Coins.receiveGift",
        args = { id = `g{seq}`, amount = 5 },
        amounts = { coins = 5 },
    }
end

-- A stored record nobody holds, with the given zones.
local function released(zones: { [string]: unknown }): { [string]: unknown }
    local meta: { [string]: unknown } = { owner = { epoch = 3, renewCount = 9 } }
    for name, zone in zones do
        meta[name] = zone
    end
    return { format = 2, data = {}, meta = meta }
end

return function(spec: SpecTypes.Spec)
    spec.test("a deposit lands once, and again is already there", function(expect)
        local world = runOnStage(1, function(stage)
            local services = stage.node("A").core.services
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered")
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered", "already there")
            expect.equal(deposit(stage.node("B").core.services, PLACE, entry(1), LIMITS), "Delivered")
        end)
        local target = findStored(world, TARGET)
        assert(target ~= nil, "no target")
        expect.equal(target.inbox, { [SOURCE .. "#1"] = entry(1) })
        expect.equal(target.record.meta.owner, { epoch = 0, renewCount = 0 }, "nobody holds it")
    end)

    spec.test("a call that raises is failed, landed or not, and the next try settles it", function(expect)
        local world = runOnStage(2, function(stage)
            local services = stage.node("A").core.services
            stage.world.faults.failNext("UpdateAsync", "u1002", "before")
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Failed")
            expect.equal(findStored(stage.world, TARGET), nil, "nothing was written")
            stage.world.faults.failNext("UpdateAsync", "u1002", "after")
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Failed", "landed, and raised")
            expect.truthy(findStored(stage.world, TARGET) ~= nil, "it is in the key")
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered")
        end)
        local target = findStored(world, TARGET)
        expect.equal(target and target.inbox, { [SOURCE .. "#1"] = entry(1) }, "once")
    end)

    spec.test("the quotas and an erased record are told apart from a failure", function(expect)
        runOnStage(3, function(stage)
            local services = stage.node("A").core.services
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered")
            expect.equal(deposit(services, PLACE, entry(2), LIMITS), "Delivered")
            expect.equal(deposit(services, PLACE, entry(3), LIMITS), "InboxFull", "two of one sender")
            expect.equal(deposit(services, PLACE, entry(1, "player/u1003"), LIMITS), "Delivered")
            expect.equal(deposit(services, PLACE, entry(1, "player/u1004"), LIMITS), "InboxFull", "three in the inbox")

            local erased = released({ erased = 1796054400 })
            stage.world.backend.write(TransferFormat.PLAYER_STORE, "u1005", erased, nil, "spec", "SetAsync")
            local gone: NamingTypes.Name = { store = TransferFormat.PLAYER_STORE, key = "u1005" }
            expect.equal(deposit(services, gone, entry(1), LIMITS), "Erased")
        end)
    end)

    spec.test("a cancel on a cached value is believed only once a fresh read agrees", function(expect)
        local world = runOnStage(4, function(stage)
            local backend = stage.world.backend
            stage.world.cache.lifetime.min, stage.world.cache.lifetime.max = 4, 4
            local services = stage.node("A").core.services
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered")
            -- The owner consumes the entry on another server: this server's cache still shows it.
            backend.write(PLACE.store, PLACE.key, released({ applied = { [SOURCE] = 1 } }), nil, "spec", "SetAsync")
            expect.equal(deposit(services, PLACE, entry(1), LIMITS), "Delivered", "already applied, on the fresh read")
            local consumed = findStored(stage.world, TARGET)
            expect.equal(consumed and consumed.inbox, {}, "not put back")

            -- The cache shows entry 2 in the inbox while the key lost it (a restore): the cancel
            -- is not believed, and the entry is there again once the cache lets the write through.
            expect.equal(deposit(services, PLACE, entry(2), LIMITS), "Delivered")
            backend.write(PLACE.store, PLACE.key, released({ applied = { [SOURCE] = 1 } }), nil, "spec", "SetAsync")
            expect.equal(deposit(services, PLACE, entry(2), LIMITS), "Failed", "the cache says there, the key says not")
            stage.sleep(5)
            expect.equal(deposit(services, PLACE, entry(2), LIMITS), "Delivered")
        end)
        local target = findStored(world, TARGET)
        expect.equal(target and target.inbox, { [SOURCE .. "#2"] = entry(2) })
    end)

    spec.test("the sweeper deposits a pair in order and stops at the first that does not land", function(expect)
        local after = runOnStage(5, function(stage)
            local world = stage.world
            local node = stage.node("A")
            local services, locate = node.core.services, node.core.host.locate
            local source: NamingTypes.Name = { store = TransferFormat.PLAYER_STORE, key = "u1001" }
            local function to(target: string, seq: number): InboxTypes.Delivery
                local delivery = entry(seq)
                delivery.to = target
                return delivery
            end
            local outbox = {
                ["player/u1002#2"] = entry(2),
                ["player/u1002#1"] = entry(1),
                ["player/u1003#1"] = to("player/u1003", 1),
                ["player/u1003#2"] = to("player/u1003", 2),
            }
            expect.equal(sweepOutboxAsync(locate, LIMITS, "player/u1001", services).outcome, "Absent")
            world.backend.write(source.store, source.key, released({ outbox = outbox }), nil, "spec", "SetAsync")

            world.faults.failNext("UpdateAsync", "u1003", "before")
            local first = sweepOutboxAsync(locate, LIMITS, "player/u1001", services)
            expect.equal(first, { outcome = "Swept", delivered = 2, waiting = 2 })
            expect.equal(findStored(world, "player/u1003"), nil, "the second was not sent ahead of the first")
            local second = sweepOutboxAsync(locate, LIMITS, "player/u1001", services)
            expect.equal(second, { outcome = "Swept", delivered = 4, waiting = 0 })

            local held = released({ outbox = outbox })
            held.meta = { owner = { sessionId = "job#1", epoch = 4, renewCount = 0 }, outbox = outbox }
            world.backend.write(source.store, source.key, held, nil, "spec", "SetAsync")
            expect.equal(
                sweepOutboxAsync(locate, LIMITS, "player/u1001", services).outcome,
                "Held",
                "left to its holder"
            )
        end)
        local target = findStored(after, "player/u1003")
        expect.equal(target and target.inbox["player/u1001#2"] ~= nil, true)
    end)
end
