local DropFormat = require("./DropFormat")
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransferGameTypes = require("../../bench/transfers/TransferGameTypes")
local TransferTypes = require("../../bench/transfers/TransferTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local findStored = require("../../bench/transfers/findStored")
local numberOf = require("../../bench/transfers/numberOf")
local operationNamed = require("../../bench/libraries/operationNamed")
local readGround = require("./readGround")
local runOnStage = require("../../bench/transfers/runOnStage")
local shaped = require("../../bench/transfers/shaped")

local BAG: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function items(node: TransferTypes.Node, userId: number): { [string]: string }
    return shaped(BAG, node.core.read(userId, "bag")).items
end

local function reason(result: KuraTypes.Result<nil>?): string?
    return if result ~= nil and not result.ok then result.reason else nil
end

-- Two players on one server, the first with a sword that is saved.
local function start(stage: TransferTypes.Stage, node: TransferTypes.Node): string
    stage.join(node, 1001)
    stage.join(node, 1002)
    stage.joined(node, 1001, 30)
    stage.joined(node, 1002, 30)
    local sword = stage.mintItem(node, 1001)
    assert(sword ~= nil, "no sword")
    stage.sleep(11)
    return sword
end

return function(spec: SpecTypes.Spec)
    spec.test("a dropped item stays in its dropper's record, marked and listed in one write", function(expect)
        local sword = ""
        local world = runOnStage(1, function(stage)
            local a = stage.node("A")
            stage.world.watchCommits(function(commit)
                local stored = if commit.key == "u1001" then findStored(stage.world, "player/u1001") else nil
                if stored ~= nil then
                    local listed = readGround(stored.record.zones.ground)
                    for id, state in shaped(BAG, stored.record.data.bag or BAG).items do
                        expect.equal(listed[id] ~= nil, state == "ground", "the list and the mark agree")
                    end
                end
            end)
            sword = start(stage, a)
            expect.truthy(stage.drop(a, 1001, sword), "dropped")
            expect.equal(items(a, 1001), { [sword] = "ground" }, "still the dropper's")
            expect.equal(a.drops.onGround(), { [sword] = 1001 })
            expect.equal(reason(a.drops.drop(1001, a.items, sword, { id = sword })), "AlreadyDropped")
            expect.equal(reason(a.drops.drop(1003, a.items, sword, { id = sword })), "NotLoaded")
            expect.equal(reason(a.drops.drop(1002, a.items, "no-such", { id = "no-such" })), "Refused")
            local blob = { id = "no-such", note = bufferOf(1) }
            expect.equal(reason(a.drops.drop(1002, a.items, "no-such", blob)), "Invalid", "a buffer in the arguments")
            stage.sleep(11)
        end)
        local dropper = findStored(world, "player/u1001")
        assert(dropper ~= nil, "no dropper")
        expect.equal(
            readGround(dropper.record.zones.ground),
            { [sword] = { kind = "Bag.item", args = { id = sword } } }
        )
        expect.equal(shaped(BAG, dropper.record.data.bag).items, { [sword] = "ground" })
    end)

    spec.test("past maxItems on the ground a drop is refused with TooMany and the item stays held", function(expect)
        runOnStage(5, function(stage)
            local a = stage.node("A", { maxItems = 1 })
            local sword = start(stage, a)
            local shield = stage.mintItem(a, 1001)
            assert(shield ~= nil, "no shield")
            expect.truthy(stage.drop(a, 1001, sword), "the first item")
            expect.equal(reason(a.drops.drop(1001, a.items, shield, { id = shield })), "TooMany")
            expect.equal(items(a, 1001), { [sword] = "ground", [shield] = "held" })
            stage.sleep(11)
        end)
    end)

    spec.test("a game's allow hook turns drops and pick-ups off", function(expect)
        runOnStage(1, function(stage)
            local a = stage.node("A")
            local sword = start(stage, a)
            local closed = true
            a.store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
                return if closed and request.origin == "debit" then "Closed" else nil
            end)
            expect.equal(reason(a.drops.drop(1001, a.items, sword, { id = sword })), "Closed")
            closed = false
            expect.truthy(stage.drop(a, 1001, sword), "dropped")
            closed = true
            expect.equal(reason(a.drops.pickUp(1002, sword).result()), "Closed")
            expect.equal(a.drops.onGround(), { [sword] = 1001 }, "still on the ground")
        end)
    end)

    spec.test("a pick-up is a transfer from the dropper to the picker", function(expect)
        local sword = ""
        local seq = 0
        local world = runOnStage(2, function(stage)
            local a = stage.node("A")
            sword = start(stage, a)
            stage.drop(a, 1001, sword)
            local taken = stage.pickUp(a, 1002, sword)
            seq = numberOf(taken)
            assert(taken ~= nil, "no taken")
            expect.equal(taken.status(), "pending")
            expect.equal(items(a, 1001), {}, "the debit is in memory at once")
            expect.equal(items(a, 1002), {}, "the picker has it once the dropper's save landed")
            expect.equal(a.drops.onGround(), {})
            expect.equal(reason(stage.pickUp(a, 1002, sword) and a.drops.takeBack(sword)), "NotOnGround")
            stage.sleep(1)
            expect.equal(items(a, 1002), { [sword] = "held" })
            stage.sleep(11)
            expect.equal(taken.status(), "done")
            stage.sleep(11)
        end)
        local dropper, picker = findStored(world, "player/u1001"), findStored(world, "player/u1002")
        assert(dropper ~= nil and picker ~= nil, "no dropper")
        expect.equal(dropper.record.zones.ground, nil, "no zone when nothing is on the ground")
        expect.equal(dropper.outbox, {})
        expect.equal(shaped(BAG, picker.record.data.bag).items, { [sword] = "held" })
        expect.equal(picker.applied, { ["player/u1001"] = seq })
    end)

    spec.test("an item nobody takes goes back to its owner: taken back, or after the delay", function(expect)
        runOnStage(3, function(stage)
            local a = stage.node("A")
            local sword = start(stage, a)
            stage.drop(a, 1001, sword)
            local own = stage.pickUp(a, 1001, sword)
            expect.equal(own and own.status(), "done", "the dropper picks up their own item: no transfer")
            expect.equal(items(a, 1001), { [sword] = "held" })
            expect.equal(a.inbox.outgoing(1001), {})

            stage.drop(a, 1001, sword)
            stage.sleep(DropFormat.DROP_RETURN_SECONDS - 1)
            expect.equal(items(a, 1001), { [sword] = "ground" })
            stage.sleep(2)
            expect.equal(items(a, 1001), { [sword] = "held" }, "given back after the delay")
            expect.equal(a.drops.onGround(), {})
            local late = stage.pickUp(a, 1002, sword)
            expect.equal(reason(late and late.result()), "NotOnGround")
        end)
    end)

    spec.test("after a crash the item is the dropper's again at the next load, saved drop or not", function(expect)
        for seed, wait in { 0, 12 } do
            local sword = ""
            local world = runOnStage(seed, function(stage)
                local a, b = stage.node("A"), stage.node("B")
                sword = start(stage, a)
                stage.drop(a, 1001, sword)
                stage.sleep(wait)
                a.server.crash()
                stage.join(b, 1001)
                expect.truthy(stage.joined(b, 1001, 60), "taken over")
                expect.equal(items(b, 1001), { [sword] = "held" })
                expect.equal(b.drops.onGround(), {}, "the ground of the dead server is gone")
                stage.sleep(11)
            end)
            local dropper = findStored(world, "player/u1001")
            assert(dropper ~= nil, "no dropper")
            expect.equal(dropper.record.zones.ground, nil)
            expect.equal(shaped(BAG, dropper.record.data.bag).items, { [sword] = "held" })
        end
    end)

    spec.test("a pick-up after the dropper left is refused, and the item is theirs when they return", function(expect)
        runOnStage(5, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            local sword = start(stage, a)
            stage.drop(a, 1001, sword)
            stage.leave(a, 1001)
            stage.sleep(2)
            local late = stage.pickUp(a, 1002, sword)
            expect.equal(reason(late and late.result()), "NotOnGround")
            stage.join(b, 1001)
            stage.joined(b, 1001, 30)
            expect.equal(items(b, 1001), { [sword] = "held" })
        end)
    end)

    spec.test("a pick-up while the dropper's release is on its way is refused as not on the ground", function(expect)
        runOnStage(7, function(stage)
            local a = stage.node("A")
            local sword = start(stage, a)
            stage.drop(a, 1001, sword)
            stage.sleep(11)
            -- The release was asked for and has not landed: the record is no longer held for value.
            stage.leave(a, 1001)
            stage.sleep(0.01)
            local racing = stage.pickUp(a, 1002, sword)
            expect.equal(reason(racing and racing.result()), "NotOnGround")
            expect.equal(a.drops.onGround(), {}, "and the ground forgot it")
            stage.sleep(3)
            expect.equal(items(a, 1002), {}, "the picker got nothing")
        end)
    end)

    spec.test("in tests, a drop operation that moves value raises", function(expect)
        local message = expect.fails(function()
            runOnStage(6, function(stage)
                local a = stage.node("A")
                local sword = start(stage, a)
                local losing = a.drops.kind({
                    name = "Bag.lost",
                    drop = operationNamed("Bag.give", "bag"),
                    restore = operationNamed("Bag.restore", "bag"),
                    transfer = a.hand,
                })
                a.drops.drop(1001, losing, sword, { id = sword })
                stage.sleep(1)
            end)
        end)
        expect.truthy(string.find(message, "a drop must only mark the item", 1, true), message)
    end)
end
