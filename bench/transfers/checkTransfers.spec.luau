local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local SpecTypes = require("../spec/SpecTypes")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local checkTransfers = require("./checkTransfers")
local createPending = require("../../src/libraries/createPending")
local deposit = require("../../src/modules/inbox/deposit")
local limitsOf = require("../../src/modules/inbox/limitsOf")
local resumeNow = require("../spec/resumeNow")
local runInWorld = require("../spec/runInWorld")
local runOnStage = require("./runOnStage")

local A, B = "player/u1001", "player/u1002"
local LIMITS: InboxTypes.Limits = limitsOf({ inboxMaxEntries = 100, inboxMaxPerSender = 10 })

local function gift(seq: number, id: string, amount: number): InboxTypes.Delivery
    return {
        from = A,
        to = B,
        seq = seq,
        operation = "Coins.receiveGift",
        args = { id = id, amount = amount },
        amounts = { coins = amount },
    }
end

-- Writes a record nobody holds, with the given slices and zones.
-- The slices and the zones are whatever a test wants the key to hold, so they come as `unknown`.
local function write(world: WorldTypes.World, key: string, data: unknown, zones: unknown)
    local meta: { [unknown]: unknown } = { owner = { epoch = 1, renewCount = 1 } }
    local given: { [unknown]: unknown } = asTable(zones) or {}
    for name, zone in given do
        meta[name] = zone
    end
    local value = { format = 2, data = data, meta = meta }
    world.backend.write(TransferFormat.PLAYER_STORE, key, value, nil, "spec", "SetAsync")
end

local function coins(balance: number, minted: number, sent: { [string]: number }, received: { [string]: number })
    return { balance = balance, minted = minted, sent = sent, received = received }
end

-- The ids of the violations found in a world the body filled, sorted.
local function breaches(
    rested: boolean,
    fill: (world: WorldTypes.World) -> (),
    started: { TransferTypes.Pending }?
): { string }
    local world = runInWorld(1, fill)
    local report = checkTransfers({
        scenario = "spec",
        seed = 1,
        world = world,
        started = started or {},
        quotaBreaches = {},
        rested = rested,
        counters = {},
        seconds = 0,
        steps = 0,
    })
    local ids: { string } = {}
    for _, violation in report.violations do
        -- A hand-made state that is not at rest says so; that is not what these tests look at.
        if rested or violation.rule ~= "the run did not come to rest" then
            table.insert(ids, `{violation.id}: {violation.rule}`)
        end
    end
    table.sort(ids)
    return ids
end

return function(spec: SpecTypes.Spec)
    spec.test("a gift debited once and credited once breaks nothing, at rest or on its way", function(expect)
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { coins = coins(70, 100, { g1 = 30 }, {}) }, { sent = { [B] = 1 } })
                write(world, "u1002", { coins = coins(30, 0, {}, { g1 = 30 }) }, { applied = { [A] = 1 } })
            end),
            {}
        )
        local onItsWay = function(world: WorldTypes.World)
            local outbox = { [B .. "#1"] = gift(1, "g1", 30) }
            write(world, "u1001", { coins = coins(70, 100, { g1 = 30 }, {}) }, { sent = { [B] = 1 }, outbox = outbox })
        end
        expect.equal(breaches(false, onItsWay), {}, "in an outbox is not lost")
        expect.equal(breaches(true, onItsWay), { "T3: an entry is still on its way at rest" })
    end)

    spec.test("a gift credited twice, lost, or credited from nowhere is caught", function(expect)
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { coins = coins(70, 100, { g1 = 30 }, {}) }, nil)
                write(world, "u1002", { coins = coins(60, 0, {}, { g1 = 60 }) }, nil)
            end),
            { "T3: a gift was credited more than once" }
        )
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { coins = coins(70, 100, { g1 = 30 }, {}) }, nil)
                write(world, "u1002", { coins = coins(0, 0, {}, {}) }, nil)
            end),
            { "T3: a gift was lost: its debit is durable, nothing is credited or on its way" }
        )
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { coins = coins(100, 100, {}, {}) }, nil)
                write(world, "u1002", { coins = coins(30, 0, {}, { g1 = 30 }) })
            end),
            { "T1: a credit is durable without its debit" }
        )
        expect.equal(
            breaches(false, function(world)
                local inbox = { [A .. "#1"] = gift(1, "g1", 30) }
                write(world, "u1001", { coins = coins(70, 100, { g1 = 30 }, {}) }, nil)
                write(world, "u1002", { coins = coins(30, 0, {}, { g1 = 30 }) }, { inbox = inbox })
            end),
            { "T3: a gift is credited and still on its way" },
            "credited while its entry is still above applied"
        )
    end)

    spec.test("an item in two places, in none, or on the ground without its list is caught", function(expect)
        local function bag(items: { [string]: string }, minted: { [string]: boolean })
            return { items = items, minted = minted, gave = {}, got = {} }
        end
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { bag = bag({ sword = "held" }, { sword = true }) }, nil)
                write(world, "u1002", { bag = bag({ sword = "held" }, {}) }, nil)
            end),
            { "I1: a unique item is in two places" }
        )
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { bag = bag({}, { sword = true }) }, nil)
            end),
            { "I1: a unique item is in no place" }
        )
        expect.equal(
            breaches(false, function(world)
                write(world, "u1001", { bag = bag({ sword = "ground" }, { sword = true }) }, nil)
            end),
            { "T1: the ground list of a record and the marks of its bag disagree" }
        )
        expect.equal(
            breaches(true, function(world)
                local ground = { sword = { kind = "Bag.item", args = { id = "sword" } } }
                write(world, "u1001", { bag = bag({ sword = "ground" }, { sword = true }) }, { ground = ground })
            end),
            { "T1: a dropped item did not go back to its owner" }
        )
    end)

    spec.test("letters out of order, twice, or lost are caught", function(expect)
        local function mail(wrote: { string }, letters: { string })
            return { wrote = wrote, letters = letters }
        end
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { mail = mail({ B .. ":1", B .. ":2" }, {}) }, nil)
                write(world, "u1002", { mail = mail({}, { A .. ":2", A .. ":1" }) }, nil)
            end),
            { "E2: the letters of a pair arrived out of order" }
        )
        expect.equal(
            breaches(true, function(world)
                write(world, "u1001", { mail = mail({ B .. ":1", B .. ":2" }, {}) }, nil)
                write(world, "u1002", { mail = mail({}, { A .. ":1", A .. ":1" }) }, nil)
            end),
            {
                "T3: a letter was delivered more than once",
                "T3: a letter was lost: written durably, not arrived and not on its way",
            }
        )
    end)

    spec.test("a transfer reported done that its target does not have is caught", function(expect)
        local control = createPending(`{A}>{B}#1`, resumeNow, function() end)
        control.settle("done", { ok = true, value = nil })
        expect.equal(
            breaches(false, function(world)
                write(world, "u1002", {}, nil)
            end, { control.pending }),
            { "A6: a transfer reported as done is not in its target's record" }
        )
    end)

    spec.test("a deposit sent ahead of an earlier one loses it, which is why they go in sequence", function(expect)
        -- What the delivery loop and the sweeper never do, done by hand: entry 2 before entry 1.
        local after = runOnStage(7, function(stage)
            local world = stage.world
            local b = stage.node("B")
            local place: NamingTypes.Name = { store = TransferFormat.PLAYER_STORE, key = "u1002" }
            local outbox = { [B .. "#1"] = gift(1, "g1", 5), [B .. "#2"] = gift(2, "g2", 5) }
            local data = { coins = coins(90, 100, { g1 = 5, g2 = 5 }, {}) }
            write(world, "u1001", data, { sent = { [B] = 2 }, outbox = outbox })
            expect.equal(deposit(b.core.services, place, gift(2, "g2", 5), LIMITS), "Delivered")
            stage.join(b, 1002)
            stage.joined(b, 1002, 30)
            stage.sleep(11)
            expect.equal(deposit(b.core.services, place, gift(1, "g1", 5), LIMITS), "Delivered", "refused as applied")
            stage.sleep(11)
            stage.leave(b, 1002)
            stage.sleep(5)
        end)
        local report = checkTransfers({
            scenario = "spec",
            seed = 7,
            world = after,
            started = {},
            quotaBreaches = {},
            rested = false,
            counters = {},
            seconds = 0,
            steps = 0,
        })
        expect.equal(#report.violations, 2, "the gift that is lost, and a run that was not brought to rest")
        local lost = report.violations[2]
        expect.equal(lost.id, "T3")
        expect.truthy(string.find(lost.detail, "g1", 1, true), lost.detail)
    end)
end
