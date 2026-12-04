-- Structured logging (requirement X7): each protocol step emits its `debug` event with its fields,
-- nothing is emitted at `debug` while it is off, it is switched live, and a sink the game puts in
-- the report port receives every event.
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createInbox = require("../../../modules/inbox/createInbox")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local formatLog = require("./formatLog")

type Coins = { balance: number }

local ALICE, BOB = 1234567890, 2345678901
local EMPTY: Coins = { balance = 0 }

local function coinsGame(services: ServiceTypes.Services, debug: boolean)
    local store = createStore({ services = services, storeName = "spec", debug = debug })
    local coins = store.slice({
        key = "coins",
        default = EMPTY,
        valuables = {
            coins = function(data: Coins): number
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data: Coins, amount: number): (Coins?, number)
            return { balance = data.balance + amount }, amount
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data: Coins, amount: number): (Coins?, number)
            if data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, amount
        end,
    })
    return store, earn, spend
end

-- The events of one step, in order.
local function eventsOf(logs: { ServiceTypes.LogEvent }, step: ServiceTypes.LogStep): { ServiceTypes.LogEvent }
    local found: { ServiceTypes.LogEvent } = {}
    for _, event in logs do
        if event.step == step then
            table.insert(found, event)
        end
    end
    return found
end

return function(spec: SpecTypes.Spec)
    spec.test("each step of the protocol emits its event with its fields", function(expect)
        local world = createMemoryWorld()
        local a = coinsGame(world.server("a"), true)
        a.loadAsync(ALICE)
        local acquired = eventsOf(world.logs, "acquire")[1]
        expect.equal(acquired.level, "debug")
        expect.equal(acquired.record, "player/u1234567890")
        expect.equal(acquired.user, ALICE)
        expect.equal(acquired.session, "a#1")
        expect.equal(acquired.epoch, 1)
        expect.equal(acquired.outcome, "Acquired")
        expect.truthy(acquired.durations ~= nil and acquired.durations.load ~= nil, "the load is timed")
        expect.equal(acquired.message, formatLog(acquired))

        a.saveAsync(ALICE)
        expect.equal(eventsOf(world.logs, "save")[1].outcome, "Saved")
        world.advance(SessionFormat.RENEW_PERIOD_SECONDS + 1)
        expect.equal(eventsOf(world.logs, "renew")[1].outcome, "Saved", "the timer's save is a renewal")

        -- Another server asks for the record: sent there, received here, then the release.
        local b = coinsGame(world.server("b"), true)
        local thread = coroutine.create(function()
            b.loadAsync(ALICE)
        end)
        coroutine.resume(thread)
        world.advance(SessionFormat.RENEW_PERIOD_SECONDS * 3)
        local requests = eventsOf(world.logs, "releaseRequest")
        expect.equal(requests[1].outcome, "Sent")
        expect.equal(requests[1].session, "b#1")
        expect.equal(requests[2].outcome, "Received")
        expect.equal(requests[2].session, "a#1")
        expect.equal(eventsOf(world.logs, "release")[1].outcome, "Saved")
        expect.equal(eventsOf(world.logs, "canMoveValue")[1].outcome, "Yes", "value can move from the load")
        local ofA: { ServiceTypes.LogEvent } = {}
        for _, event in eventsOf(world.logs, "canMoveValue") do
            if event.session == "a#1" then
                table.insert(ofA, event)
            end
        end
        expect.equal(ofA[#ofA].outcome, "No", "and not from the release")
        local taken = eventsOf(world.logs, "acquire")
        expect.equal(taken[#taken].session, "b#1")
        expect.equal(taken[#taken].epoch, 2)

        -- The holder stops: the next load takes the record over.
        world.stop("b")
        local c = coinsGame(world.server("c"), true)
        local taker = coroutine.create(function()
            c.loadAsync(ALICE)
        end)
        coroutine.resume(taker)
        world.advance(SessionFormat.LEASE_SECONDS * 4)
        local takeover = eventsOf(world.logs, "takeover")[1]
        expect.truthy(takeover ~= nil, "a takeover event")
        if takeover ~= nil then
            expect.equal(takeover.session, "c#1")
            expect.equal(takeover.epoch, 3)
        end
    end)

    spec.test("a transfer logs its sending and its credit", function(expect)
        local world = createMemoryWorld()
        local store, earn, spend = coinsGame(world.server("a"), true)
        local inbox = createInbox(store)
        local gift = inbox.transfer({ name = "Gift.coins", debit = spend, credit = earn })
        store.loadAsync(ALICE)
        store.loadAsync(BOB)
        store.apply(ALICE, earn, 10)
        world.advance(1)
        inbox.send(ALICE, BOB, gift, 4)
        world.advance(SessionFormat.RENEW_PERIOD_SECONDS * 3)
        local transfers = eventsOf(world.logs, "transfer")
        expect.equal(transfers[1].outcome, "Sent")
        expect.equal(transfers[1].operation, "Gift.coins")
        expect.equal(transfers[1].counterpart, "player/u2345678901")
        local credited = transfers[#transfers]
        expect.equal(credited.outcome, "Credited")
        expect.equal(credited.user, BOB)
        expect.equal(credited.counterpart, "player/u1234567890")
    end)

    spec.test("nothing is emitted at debug while it is off, and it is switched live", function(expect)
        local world = createMemoryWorld()
        local store = coinsGame(world.server("a"), false)
        store.loadAsync(ALICE)
        store.saveAsync(ALICE)
        expect.equal(#world.logs, 0)
        store.setDebug(true)
        store.saveAsync(ALICE)
        expect.equal(#eventsOf(world.logs, "save"), 1)
        store.setDebug(false)
        store.saveAsync(ALICE)
        expect.equal(#eventsOf(world.logs, "save"), 1)
    end)

    spec.test("setDebug with ids traces those records alone, and without them every record", function(expect)
        local world = createMemoryWorld()
        local store = coinsGame(world.server("a"), false)
        store.setDebug(true, { ALICE })
        store.loadAsync(ALICE)
        store.loadAsync(BOB)
        store.saveAsync(ALICE)
        store.saveAsync(BOB)
        local users: { [number | string]: boolean } = {}
        for _, event in world.logs do
            local user = event.user
            if event.level == "debug" and user ~= nil then
                users[user] = true
            end
        end
        expect.equal(users[ALICE], true, "the events of Alice")
        expect.equal(users[BOB], nil, "and none of Bob")
        expect.equal(#eventsOf(world.logs, "save"), 1)

        store.setDebug(true)
        store.saveAsync(BOB)
        expect.equal(eventsOf(world.logs, "save")[2].user, BOB, "every record again")
        store.setDebug(false)
        store.saveAsync(BOB)
        expect.equal(#eventsOf(world.logs, "save"), 2)
        local wrong = expect.fails(function()
            local ids: { unknown } = { true }
            -- `any`: the analysis refuses a list that is not of ids, which a live config can hold.
            local call: any = store.setDebug
            call(true, ids)
        end)
        expect.truthy(string.find(wrong, "setDebug: each id is a user id or a world id, got a boolean", 1, true) ~= nil)
    end)

    spec.test("a sink put in the report port by the game receives every event", function(expect)
        local world = createMemoryWorld()
        local services = world.server("a")
        local received: { string } = {}
        services.report.log = function(event: ServiceTypes.LogEvent)
            table.insert(received, event.step)
        end
        local store = coinsGame(services, true)
        local session = store.loadAsync(ALICE)
        store.saveAsync(ALICE)
        if session.ok then
            store.releaseAsync(session.value)
        end
        expect.equal(received, { "acquire", "canMoveValue", "save", "canMoveValue", "release" })
        expect.equal(#world.logs, 0, "the world's own sink was replaced")
    end)

    spec.test("the message is one line built from the fields", function(expect)
        local event: ServiceTypes.LogEvent = {
            level = "debug",
            step = "save",
            message = "",
            record = "player/u1234567890",
            user = ALICE,
            session = "a#1",
            epoch = 3,
            outcome = "Saved",
            durations = { call = 0.12 },
        }
        expect.equal(
            formatLog(event),
            "[kura] debug save player/u1234567890 user=1234567890 session=a#1 epoch=3 outcome=Saved call=0.120s"
        )
    end)
    spec.test("a sink that yields holds no step, and still receives every event in order", function(expect)
        local world = createMemoryWorld()
        local services = world.server("a")
        local received: { ServiceTypes.LogStep } = {}
        services.report.log = function(event: ServiceTypes.LogEvent)
            -- A game's logger that waits on the network before it writes.
            services.tasks.wait(30)
            table.insert(received, event.step)
        end
        local store, earn, spend = coinsGame(services, true)
        local inbox = createInbox(store)
        local gift = inbox.transfer({ name = "Gift.coins", debit = spend, credit = earn })
        -- In a thread of the world: a load held by the sink would leave `loaded` false, not stop the spec.
        local loaded = false
        services.tasks.spawn(function()
            loaded = store.loadAsync(ALICE).ok and store.loadAsync(BOB).ok
        end)
        expect.truthy(loaded, "the loads did not wait for the sink")
        store.apply(ALICE, earn, 10)
        inbox.send(ALICE, BOB, gift, 4)
        world.advance(SessionFormat.RENEW_PERIOD_SECONDS * 3)
        expect.equal(received[1], "acquire")
        local transfer: ServiceTypes.LogStep = "transfer"
        expect.truthy(table.find(received, transfer) ~= nil, "the sink received the transfer")
        expect.equal(world.failures, {})
    end)
end
