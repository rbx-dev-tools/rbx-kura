local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransferGameTypes = require("../../../bench/transfers/TransferGameTypes")
local TransferTypes = require("../../../bench/transfers/TransferTypes")
local WorldTypes = require("../../../bench/sim/WorldTypes")
local applyInbox = require("./applyInbox")
local createCore = require("../../../bench/transfers/createCore")
local createInbox = require("./createInbox")
local declareCoins = require("../../../bench/transfers/declareCoins")
local deliverEntry = require("./deliverEntry")
local findStored = require("../../../bench/transfers/findStored")
local runInWorld = require("../../../bench/spec/runInWorld")
local safeRun = require("../../libraries/safeRun")
local shaped = require("../../../bench/transfers/shaped")
local transfer = require("./transfer")

local TARGET = "player/u1002"
local COINS: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }
-- The entries here carry small numbers, far older than any window: nothing is forgotten.
local KEEP_ALL: InboxTypes.Config = { appliedKeepSeconds = math.huge }

local function entry(from: string, seq: number, operation: string?): InboxTypes.Delivery
    return {
        from = from,
        to = TARGET,
        seq = seq,
        -- The pair has no gap here: each entry follows the one numbered before it.
        after = seq - 1,
        operation = operation or "Coins.receiveGift",
        args = { id = `{from}#{seq}`, amount = 5 },
        amounts = { coins = 5 },
    }
end

-- One server that holds the target's record, with the module's state in hand.
local function onServer(
    seed: number,
    config: InboxTypes.Config?,
    body: (
        world: WorldTypes.World,
        core: TransferTypes.Core,
        state: InboxTypes.State,
        session: KuraTypes.Session
    ) -> ()
)
    local problem: string? = nil
    runInWorld(seed, function(world: WorldTypes.World)
        local server = world.addServer("A")
        local core, store = createCore(server, world)
        local inbox, state = createInbox(store, config)
        declareCoins(core, inbox, false)
        -- The server stops whatever the body did: left running, it would save for ever.
        local failure = safeRun(function()
            local session = core.load(1002)
            assert(session ~= nil, "no session")
            body(world, core, state, session)
        end)
        problem = if failure ~= nil then failure.traceback else nil
        server.crash()
    end)
    if problem ~= nil then
        error(problem, 0)
    end
end

local function balance(core: TransferTypes.Core): number
    return shaped(COINS, core.read(1002, "coins")).balance
end

return function(spec: SpecTypes.Spec)
    spec.test("a held target one entry behind is credited in memory, and confirmed by its save", function(expect)
        onServer(1, KEEP_ALL, function(_, core, state, session)
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "Later", "credited, not saved yet")
            expect.equal(balance(core), 5)
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "Later", "asked again, credited once")
            expect.equal(balance(core), 5)
            expect.equal(core.save(session), "Saved")
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "Delivered")
            expect.equal(deliverEntry(state, entry("player/u1", 2)), "Later", "the next of the pair")
            expect.equal(balance(core), 10)
        end)
    end)

    spec.test("a held target further behind gets the entry in its key, not in its memory", function(expect)
        onServer(2, KEEP_ALL, function(world, core, state, session)
            -- Entry 1 of this pair is somewhere the target's memory has not seen: entry 2 given
            -- in memory would move `applied` past it.
            expect.equal(deliverEntry(state, entry("player/u1", 2)), "Delivered")
            expect.equal(balance(core), 0, "not credited ahead of entry 1")
            local stored = findStored(world, TARGET)
            expect.truthy(stored ~= nil and stored.inbox["player/u1#2"] ~= nil, "it waits in the key")
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "Later")
            expect.equal(core.save(session), "Saved")
            expect.equal(balance(core), 10, "the save saw entry 2 in the inbox and credited it after entry 1")
            expect.equal(core.save(session), "Saved")
            local after = findStored(world, TARGET)
            assert(after ~= nil, "no after")
            expect.equal(after.applied, { ["player/u1"] = 2 })
            expect.equal(after.inbox, {})
        end)
    end)

    spec.test("a held target that forgot its source never credits in memory at or below its floor", function(expect)
        onServer(6, { appliedKeepSeconds = 0 }, function(world, core, state, session)
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "Later", "credited in memory")
            expect.equal(core.save(session), "Saved")
            expect.equal(core.host.zone(session, "applied"), {}, "forgotten once the key holds it")
            expect.equal(core.host.zone(session, "appliedFloor"), 1)
            local replay = deliverEntry(state, entry("player/u1", 1))
            expect.equal(replay, "Delivered", "the key still holds the number: already applied")
            expect.equal(core.save(session), "Saved")
            expect.equal(deliverEntry(state, entry("player/u1", 1)), "TooOld", "then below the floor of the key")
            expect.equal(balance(core), 5)
            expect.equal(deliverEntry(state, entry("player/u1", 2)), "Delivered", "above the floor: to the key")
            expect.equal(core.save(session), "Saved")
            expect.equal(balance(core), 10, "credited once from the inbox")
            expect.equal(core.save(session), "Saved", "carries the credit; the source is then forgotten")
            expect.equal(core.save(session), "Saved", "carries the floor")
            local stored = findStored(world, TARGET)
            assert(stored ~= nil, "no record")
            expect.equal(stored.inbox, {})
            expect.equal(stored.appliedFloor, 2)
            expect.equal(stored.applied, {})
            expect.equal(balance(core), 10)
        end)
    end)

    spec.test("an inbox is credited by source, in sequence, each entry once", function(expect)
        onServer(3, KEEP_ALL, function(_, core, state, session)
            local inbox = {
                ["player/u1#2"] = entry("player/u1", 2),
                ["player/u2#1"] = entry("player/u2", 1),
                ["player/u1#1"] = entry("player/u1", 1),
                ["player/u1#3"] = entry("player/u1", 3, "Coins.unknownToThisBuild"),
                ["player/u1#4"] = entry("player/u1", 4),
                note = "left by a tool",
            }
            applyInbox(state, session, inbox)
            expect.equal(balance(core), 20, "four credits, the fifth parked")
            expect.equal(core.host.zone(session, "applied"), { ["player/u1"] = 4, ["player/u2"] = 1 })
            applyInbox(state, session, inbox)
            expect.equal(balance(core), 20, "seen again before the write that removes them: nothing")
            local received = shaped(COINS, core.read(1002, "coins")).received
            expect.equal(received["player/u1#1"], 5)
            expect.equal(received["player/u1#3"], nil)
        end)
    end)

    spec.test("a credit refused for now stops its source there and blocks no other", function(expect)
        onServer(4, KEEP_ALL, function(_, core, state, session)
            local apply = core.host.apply
            local busy = true
            core.host.apply = function(held, operation, args, counterpart, origin): KuraTypes.Moved
                if busy and counterpart == "player/u1" then
                    return {
                        ok = false,
                        reason = "Busy",
                        value = nil,
                        deltas = {},
                        uniquesIn = {},
                        uniquesOut = {},
                        balances = {},
                    }
                end
                return apply(held, operation, args, counterpart, origin)
            end
            local inbox = {
                ["player/u1#1"] = entry("player/u1", 1),
                ["player/u1#2"] = entry("player/u1", 2),
                ["player/u2#1"] = entry("player/u2", 1),
            }
            applyInbox(state, session, inbox)
            expect.equal(balance(core), 5, "only the other source")
            expect.equal(core.host.zone(session, "applied"), { ["player/u2"] = 1 }, "neither applied nor parked")
            expect.equal(core.host.zone(session, "parked"), nil)
            busy = false
            applyInbox(state, session, inbox)
            expect.equal(balance(core), 15)
        end)
    end)

    spec.test("a transfer is declared once, by name", function(expect)
        onServer(5, KEEP_ALL, function(_, _, state)
            local declared = transfer(state, {
                name = "Mail.note",
                debit = { name = "Mail.write" },
                credit = { name = "Mail.receive" },
            })
            expect.equal(
                declared,
                { name = "Mail.note", debit = "Mail.write", credit = "Mail.receive", channel = "gifts" }
            )
            expect.fails(function()
                transfer(state, { name = "Mail.note", debit = { name = "a" }, credit = { name = "b" } })
            end, "declared twice")
            expect.fails(function()
                transfer(state, { name = "", debit = { name = "a" }, credit = { name = "b" } })
            end, "no name")
        end)
    end)
end
