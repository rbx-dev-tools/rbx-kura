local InboxTypes = require("./InboxTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StandinFormat = require("../../../bench/standin/StandinFormat")
local TransferGameTypes = require("../../../bench/transfers/TransferGameTypes")
local TransferTypes = require("../../../bench/transfers/TransferTypes")
local bufferOf = require("../../../bench/spec/bufferOf")
local findStored = require("../../../bench/transfers/findStored")
local runOnStage = require("../../../bench/transfers/runOnStage")
local shaped = require("../../../bench/transfers/shaped")

local COINS: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }
local MAIL: TransferGameTypes.Mail = { wrote = {}, letters = {} }

local function balance(node: TransferTypes.Node, userId: number): number
    return shaped(COINS, node.standin.read(userId, "coins")).balance
end

-- Two players on the servers given, the first with 100 coins already saved.
local function start(stage: TransferTypes.Stage, a: TransferTypes.Node, b: TransferTypes.Node?)
    stage.join(a, 1001)
    stage.joined(a, 1001, 30)
    if b ~= nil then
        stage.join(b, 1002)
        stage.joined(b, 1002, 30)
    end
    stage.mint(a, 1001, 100)
    stage.sleep(11)
end

return function(spec: SpecTypes.Spec)
    spec.test("on one server the credit goes to memory and the target's save confirms it", function(expect)
        local world = runOnStage(1, function(stage)
            local a = stage.node("A")
            start(stage, a, a)
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            expect.equal(balance(a, 1001), 70, "the debit is in memory at once")
            expect.equal(balance(a, 1002), 0, "nothing reaches the target before the source's save")
            expect.equal(gift.status(), "pending")
            stage.sleep(1)
            expect.equal(balance(a, 1002), 30, "credited in memory once the debit is in the key")
            stage.sleep(11)
            expect.equal(gift.status(), "done")
            expect.equal(a.inbox.outgoing(1001), {}, "acknowledged")
            stage.sleep(11)
        end)
        local source, target = findStored(world, "player/u1001"), findStored(world, "player/u1002")
        assert(source ~= nil and target ~= nil, "no source")
        expect.equal(source.sent, { ["player/u1002"] = 1 })
        expect.equal(source.outbox, {})
        expect.equal(target.applied, { ["player/u1001"] = 1 })
        expect.equal(target.inbox, {}, "the key's inbox was never used")
        expect.equal(shaped(COINS, target.record.data.coins).balance, 30)
    end)

    spec.test("on another server the entry goes to the key and its owner credits it", function(expect)
        local world = runOnStage(2, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, b)
            local gift = stage.gift(a, 1001, 1002, 30)
            local letter = stage.letter(a, 1001, 1002)
            assert(gift ~= nil and letter ~= nil, "no gift")
            stage.sleep(2)
            expect.equal(gift.status(), "done", "done once the entry is in the target's key")
            expect.equal(balance(b, 1002), 0, "its owner has not saved since")
            stage.sleep(11)
            expect.equal(balance(b, 1002), 30)
            expect.equal(shaped(MAIL, b.standin.read(1002, "mail")).letters, { "player/u1001:1" })
            stage.sleep(11)
        end)
        local target = findStored(world, "player/u1002")
        assert(target ~= nil, "no target")
        expect.equal(target.applied, { ["player/u1001"] = 2 })
        expect.equal(target.inbox, {}, "credit, mark and removal were one write")
    end)

    spec.test("a player who never came gets a record, and the gift when they come", function(expect)
        runOnStage(3, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, nil)
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            stage.sleep(2)
            expect.equal(gift.status(), "done")
            local waiting = findStored(stage.world, "player/u1002")
            assert(waiting ~= nil, "no waiting")
            expect.equal(waiting.record.meta.owner.sessionId, nil)
            expect.truthy(waiting.inbox["player/u1001#1"] ~= nil, "in the inbox")
            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "the record loads")
            expect.equal(balance(b, 1002), 30, "credited by the load")
        end)
    end)

    spec.test("nothing leaves the source while its save cannot land", function(expect)
        runOnStage(4, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, b)
            local heal = stage.world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                store = StandinFormat.PLAYER_STORE,
                key = "u1001",
            })
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            stage.sleep(25)
            local target = findStored(stage.world, "player/u1002")
            expect.equal(target and target.inbox, {}, "no deposit without a durable debit")
            expect.equal(gift.status(), "pending")
            expect.equal(a.standin.exitsOpen(1001), false, "and value is frozen meanwhile")
            local frozen = stage.gift(a, 1001, 1002, 5)
            expect.equal(frozen and frozen.result(), { ok = false, reason = "Frozen" })
            local note = stage.letter(a, 1001, 1002)
            expect.equal(note and note.result(), { ok = false, reason = "Frozen" }, "a message too: it crosses a key")
            heal()
            stage.sleep(25)
            expect.equal(gift.status(), "done")
        end)
    end)

    spec.test("the debit, the sequence number and the outbox entry are one write", function(expect)
        runOnStage(5, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            local commits = 0
            stage.world.watchCommits(function(commit)
                local source = if commit.key == "u1001" then findStored(stage.world, "player/u1001") else nil
                if source ~= nil then
                    commits += 1
                    local gifts = 0
                    for _ in shaped(COINS, source.record.data.coins or COINS).sent do
                        gifts += 1
                    end
                    expect.equal(source.sent["player/u1002"] or 0, gifts, "sent follows the debits")
                end
            end)
            start(stage, a, b)
            for _ = 1, 5 do
                stage.gift(a, 1001, 1002, 5)
                stage.sleep(stage.random.range(0, 3))
            end
            stage.sleep(15)
            expect.truthy(commits > 5, "the source was written")
        end)
    end)

    spec.test("a burst of transfers costs one save of the source, or two, never one each", function(expect)
        runOnStage(12, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, b)
            local writes = 0
            stage.world.watchCommits(function(commit)
                if commit.key == "u1001" then
                    writes += 1
                end
            end)
            local gifts: { TransferTypes.Pending } = {}
            for _ = 1, 6 do
                local gift = stage.gift(a, 1001, 1002, 1)
                assert(gift ~= nil, "no gift")
                table.insert(gifts, gift)
            end
            stage.sleep(4)
            for _, gift in gifts do
                expect.equal(gift.status(), "done")
            end
            expect.truthy(writes <= 2, `{writes} writes of the source for six gifts`)
        end)
    end)

    spec.test("a transfer is refused before anything changes", function(expect)
        runOnStage(6, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, b)
            local function reason(pending: TransferTypes.Pending?): string?
                local result = pending and pending.result()
                return if result ~= nil and not result.ok then result.reason else nil
            end
            expect.equal(reason(stage.gift(a, 1001, 1001, 5)), "SameRecord")
            expect.equal(reason(stage.gift(a, 1003, 1002, 5)), "NotLoaded")
            expect.equal(reason(stage.gift(a, 1001, 1002, 500)), "Refused", "the debit said no")
            expect.equal(reason(a.inbox.send(1001, 1002, a.gift, { id = "g", amount = 0 / 0 })), "Invalid")
            local blob = { id = "g", amount = 1, note = bufferOf(1) }
            expect.equal(
                reason(a.inbox.send(1001, 1002, a.gift, blob)),
                "Invalid",
                "a buffer, refused before the debit"
            )
            a.standin.host.allow = function(_, channel: string): string?
                return if channel == "gifts" then "Closed" else nil
            end
            expect.equal(reason(stage.gift(a, 1001, 1002, 5)), "Closed", "the switch of the channel")
            expect.equal(reason(stage.letter(a, 1001, 1002)), nil, "another channel is open")
            a.standin.host.allow = nil
            expect.equal(balance(a, 1001), 100, "no refusal took a coin")
            expect.fails(function()
                a.inbox.send(1001, 1002, b.gift, { id = "g", amount = 1 })
            end, "a transfer of another instance")
        end, { outboxMaxEntries = 2 })

        runOnStage(7, function(stage)
            local a = stage.node("A")
            start(stage, a, nil)
            local heal = stage.world.faults.add({ kind = "error", op = "UpdateAsync", key = "u1002" })
            local first, second = stage.gift(a, 1001, 1002, 5), stage.gift(a, 1001, 1002, 5)
            expect.equal(first and first.status(), "pending")
            expect.equal(second and second.status(), "pending")
            local third = stage.gift(a, 1001, 1002, 5)
            expect.equal(third and third.result(), { ok = false, reason = "OutboxFull" })
            heal()
        end, { outboxMaxEntries = 2 })
    end)

    spec.test("a record no server holds for long collects entries, and a short session applies them", function(expect)
        -- A deposit into a world record (T4): the chest is another kind of record, under its own
        -- store, written by nobody in between.
        runOnStage(11, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, nil)
            local first = a.inbox.send(1001, "chest", a.gift, { id = "w1", amount = 10 })
            local second = a.inbox.send(1001, "chest", a.gift, { id = "w2", amount = 5 })
            stage.sleep(3)
            expect.equal(first.status(), "done")
            expect.equal(second.status(), "done")
            local waiting = stage.world.backend.read(StandinFormat.WORLD_STORE, "wchest")
            expect.truthy(waiting ~= nil, "the chest has a record of its own")

            local opened = false
            b.server.spawn(function()
                local session = b.standin.load("chest")
                assert(session ~= nil, "no session")
                expect.equal(shaped(COINS, b.standin.read("chest", "coins")).balance, 15, "credited by the load")
                expect.equal(b.standin.release(session), "Saved")
                opened = true
            end)
            stage.sleep(5)
            expect.truthy(opened, "acquire, apply the inbox, release")
            expect.equal(balance(a, 1001), 85)
        end)
    end)

    spec.test("a pair stays in order when its first entry is refused for now by a target held here", function(expect)
        runOnStage(13, function(stage)
            local a = stage.node("A")
            start(stage, a, a)
            -- The target's slice is busy, as under a transaction: its credits wait.
            local apply = a.standin.host.apply
            local busy = true
            a.standin.host.apply = function(session, operation, args, counterpart): InboxTypes.Applied
                if busy and session.record == "player/u1002" then
                    return { ok = false, reason = "Busy", deltas = {}, uniquesIn = {}, uniquesOut = {} }
                end
                return apply(session, operation, args, counterpart)
            end
            stage.letter(a, 1001, 1002)
            stage.gift(a, 1001, 1002, 30)
            stage.letter(a, 1001, 1002)
            stage.sleep(25)
            local waiting = findStored(stage.world, "player/u1002")
            assert(waiting ~= nil, "no waiting")
            expect.equal(waiting.inbox, {}, "no later entry went to the key past the first")
            expect.equal(waiting.applied, {}, "and nothing was applied or parked")
            expect.equal(waiting.parked, {})
            busy = false
            stage.sleep(25)
            expect.equal(balance(a, 1002), 30)
            local letters = shaped(MAIL, a.standin.read(1002, "mail")).letters
            expect.equal(letters, { "player/u1001:1", "player/u1001:2" }, "in the order sent")
            expect.equal(a.inbox.outgoing(1001), {})
        end)
    end)

    spec.test("a loaded outbox is delivered at once, not at the next save of its new owner", function(expect)
        runOnStage(14, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            start(stage, a, nil)
            local heal = stage.world.faults.add({ kind = "error", op = "UpdateAsync", key = "u1002" })
            stage.gift(a, 1001, 1002, 30)
            stage.sleep(3)
            stage.leave(a, 1001)
            stage.sleep(3)
            heal()
            expect.equal(findStored(stage.world, "player/u1002"), nil, "never deposited")
            stage.join(b, 1001)
            expect.truthy(stage.joined(b, 1001, 30), "the source loads elsewhere")
            stage.sleep(2)
            local target = findStored(stage.world, "player/u1002")
            expect.truthy(target ~= nil and target.inbox["player/u1001#1"] ~= nil, "delivered by the load")
        end)
    end)

    spec.test("a credit this build cannot apply is parked, and the pair goes on", function(expect)
        local world = runOnStage(8, function(stage)
            local a, b = stage.node("A"), stage.node("B", { knowsBonus = false })
            start(stage, a, b)
            stage.bonus(a, 1001, 1002, 20)
            local after = stage.gift(a, 1001, 1002, 7)
            stage.sleep(25)
            expect.equal(balance(b, 1002), 7, "the gift after it arrived")
            expect.equal(after and after.status(), "done")
            local parked = b.inbox.parked(1002)
            expect.truthy(parked["player/u1001#1"] ~= nil, "parked under its key")
            expect.equal(b.standin.counters["inbox.parked"], 1)
        end)
        local target = findStored(world, "player/u1002")
        assert(target ~= nil, "no target")
        expect.equal(target.applied, { ["player/u1001"] = 2 }, "applied moved past the parked entry")
        expect.equal(target.parked["player/u1001#1"].amounts, { coins = 20 }, "its value is kept")
        expect.equal(target.inbox, {})
    end)

    spec.test("a transfer whose session ends unconfirmed is unresolved, and still in the key", function(expect)
        local world = runOnStage(9, function(stage)
            local a = stage.node("A")
            start(stage, a, nil)
            local heal = stage.world.faults.add({ kind = "error", op = "UpdateAsync", key = "u1002" })
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            stage.sleep(3)
            stage.leave(a, 1001)
            stage.sleep(5)
            expect.equal(gift.status(), "unresolved")
            expect.equal(gift.result(), { ok = false, reason = "SessionEnded" })
            heal()
        end)
        local source = findStored(world, "player/u1001")
        expect.truthy(source ~= nil and source.outbox["player/u1002#1"] ~= nil, "the next owner delivers it")
    end)

    spec.test("in tests, a credit that does not give what the debit took raises", function(expect)
        local message = expect.fails(function()
            runOnStage(10, function(stage)
                local a = stage.node("A")
                a.standin.operation({
                    name = "Coins.receiveTwice",
                    slice = "coins",
                    run = function(data: unknown, args: unknown): (unknown, unknown)
                        local coins = shaped(COINS, data)
                        local amount = shaped({ id = "", amount = 0 }, args).amount
                        return { balance = coins.balance + 2 * amount, minted = 0, sent = {}, received = {} }, nil
                    end,
                })
                local doubling = a.inbox.transfer({
                    name = "Coins.doubling",
                    debit = { name = "Coins.giveGift" },
                    credit = { name = "Coins.receiveTwice" },
                })
                start(stage, a, a)
                a.inbox.send(1001, 1002, doubling, { id = "g", amount = 10 })
                stage.sleep(5)
            end)
        end)
        expect.truthy(string.find(message, "does not match its debit", 1, true), message)
    end)
end
