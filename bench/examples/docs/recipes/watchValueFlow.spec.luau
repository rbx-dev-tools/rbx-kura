local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local Transactions = require("../../../../modules/transactions")
local declareCoins = require("./coins")
local giftToFriend = require("./giftToFriend")
local watchValueFlow = require("./watchValueFlow")

local ALICE, BOB, GONE = 1234567890, 1234567891, 1234567892

type Call = {
    player: number,
    flow: string,
    currency: string,
    amount: number,
    ending: number,
    kind: string,
    sku: string,
}
type Post = { url: string, body: string }

-- The globals the recipe reads, over the world's services: an AnalyticsService that keeps each
-- economy event, a Players that knows everyone but `GONE`, an HttpService that keeps each post,
-- and a `task` whose threads run on the world's clock.
local function fakeRoblox(services: Kura.Services, calls: { Call }, posts: { Post }, warnings: { string })
    local analytics = {
        LogEconomyEvent = function(
            _: unknown,
            player: { UserId: number },
            flow: string,
            currency: string,
            amount: number,
            ending: number,
            kind: string,
            sku: string
        )
            table.insert(calls, {
                player = player.UserId,
                flow = flow,
                currency = currency,
                amount = amount,
                ending = ending,
                kind = kind,
                sku = sku,
            })
        end,
    }
    local players = {
        GetPlayerByUserId = function(_: unknown, userId: number): { UserId: number }?
            return if userId == GONE then nil else { UserId = userId }
        end,
    }
    local http = {
        PostAsync = function(_: unknown, url: string, body: string): string
            table.insert(posts, { url = url, body = body })
            return "ok"
        end,
        JSONEncode = function(_: unknown, value: { content: string }): string
            return `\{"content":"{value.content}"\}`
        end,
    }
    local closing: { () -> () } = {}
    local game = {
        GetService = function(_: unknown, name: string): unknown
            if name == "AnalyticsService" then
                return analytics
            elseif name == "Players" then
                return players
            end
            assert(name == "HttpService", name)
            return http
        end,
        BindToClose = function(_: unknown, fn: () -> ())
            table.insert(closing, fn)
        end,
    }
    local task = {
        spawn = function(fn: () -> ())
            services.tasks.spawn(fn)
        end,
        delay = function(seconds: number, fn: () -> ())
            services.tasks.delay(seconds, fn)
        end,
    }
    -- `any`: plain tables stand for the enums, whose types only the engine can make.
    local enum: any = { AnalyticsEconomyFlowType = { Source = "Source", Sink = "Sink" } }
    local function warn(text: string)
        table.insert(warnings, text)
    end
    return { game = game, task = task, Enum = enum, warn = warn }, closing
end

return function(spec: SpecTypes.Spec)
    spec.test("each change of a valuable reaches the economy events, summed over ten seconds", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local receipts = Receipts.create(store)
        local purchase = shared.coins.operation({
            name = "Coins.purchase",
            run = function(data, amount: number)
                data.balance += amount
                return data, data.balance
            end,
        })
        receipts.handle(1234567890, purchase, function(_receipt)
            return 500
        end)
        local calls: { Call } = {}
        local roblox, closing = fakeRoblox(services, calls, {}, {})
        watchValueFlow(store, shared.coins, roblox, function(): number
            return os.time()
        end, Transactions.create(store))
        assert(store.loadAsync(ALICE).ok, "loaded")

        store.apply(ALICE, shared.earn, 10)
        store.apply(ALICE, shared.earn, 20)
        store.apply(ALICE, shared.spend, 5)
        expect.equal(#calls, 0, "nothing is sent before the ten seconds are over")
        world.advance(10)
        local function byKind(kind: string): Call?
            for _, call in calls do
                if call.kind == kind then
                    return call
                end
            end
            return nil
        end
        expect.equal(#calls, 2, "one call for the gains, one for the spend")
        expect.equal(byKind("Gameplay"), {
            player = ALICE,
            flow = "Source",
            currency = "coins",
            amount = 30,
            ending = 30, -- the balance after the last of the two gains, before the spend
            kind = "Gameplay",
            sku = "Coins.earn",
        })
        expect.equal(byKind("Shop"), {
            player = ALICE,
            flow = "Sink",
            currency = "coins",
            amount = 5,
            ending = 25,
            kind = "Shop",
            sku = "Coins.spend",
        })

        -- A purchase is a source of its own kind.
        local before = #calls
        local info: Receipts.ReceiptInfo = { PurchaseId = "purchase-1", PlayerId = ALICE, ProductId = 1234567890 }
        expect.equal(receipts.processAsync(info), "PurchaseGranted")
        world.advance(10)
        expect.equal(#calls, before + 1)
        expect.equal(calls[before + 1].kind, "IAP")
        expect.equal(calls[before + 1].amount, 500)
        expect.equal(calls[before + 1].ending, 525)
        expect.equal(calls[before + 1].sku, "Coins.purchase")

        -- Changes still waiting when the server closes are sent by the close handler.
        store.apply(ALICE, shared.earn, 7)
        expect.equal(#calls, before + 1)
        for _, fn in closing do
            fn()
        end
        expect.equal(#calls, before + 2)
        expect.equal(calls[before + 2].amount, 7)
        expect.equal(world.failures, {})
    end)

    spec.test("a gift is a sink for the sender and a source for the receiver, both of kind Transfer", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local give = giftToFriend(store, shared.coins)
        local calls: { Call } = {}
        local roblox = fakeRoblox(services, calls, {}, {})
        watchValueFlow(store, shared.coins, roblox, function(): number
            return os.time()
        end, Transactions.create(store))
        assert(store.loadAsync(ALICE).ok and store.loadAsync(BOB).ok, "loaded")
        store.apply(ALICE, shared.earn, 80)
        give(ALICE, BOB, 50, function() end)
        world.advance(60)

        local flows: { [string]: number } = {}
        for _, call in calls do
            if call.kind == "Transfer" then
                flows[`{call.player}/{call.flow}`] = call.amount
            end
        end
        expect.equal(flows, { [`{ALICE}/Sink`] = 50, [`{BOB}/Source`] = 50 })
        expect.equal(world.failures, {})
    end)

    spec.test("a record that is no player is not sent, and a player who is gone is not either", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local calls: { Call } = {}
        local roblox = fakeRoblox(services, calls, {}, {})
        watchValueFlow(store, shared.coins, roblox, function(): number
            return os.time()
        end, Transactions.create(store))
        assert(store.loadAsync(GONE).ok, "loaded")
        store.apply(GONE, shared.earn, 10)
        world.advance(10)
        expect.equal(calls, {})
        expect.equal(world.failures, {})
    end)

    spec.test("a player above the limit in an hour gives one alarm, then one more an hour later", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local posts: { Post } = {}
        local warnings: { string } = {}
        local roblox = fakeRoblox(services, {}, posts, warnings)
        local time = 120
        watchValueFlow(store, shared.coins, roblox, function(): number
            return time
        end, Transactions.create(store))
        assert(store.loadAsync(ALICE).ok and store.loadAsync(BOB).ok, "loaded")

        store.apply(ALICE, shared.earn, 30000)
        time += 30 * 60
        store.apply(BOB, shared.earn, 45000)
        expect.equal(warnings, {}, "under the limit: nothing")
        store.apply(ALICE, shared.earn, 25000)
        expect.equal(warnings, { `{ALICE} gained 55000 coins in the last hour (limit 50000): Coins.earn (game) 55000` })
        expect.equal(#posts, 1, "the same line goes to the webhook")
        expect.equal(posts[1].url, "https://example.com/your-webhook")
        expect.truthy(string.find(posts[1].body, `{ALICE} gained 55000 coins`, 1, true) ~= nil, posts[1].body)

        store.apply(ALICE, shared.earn, 1000)
        expect.equal(#warnings, 1, "one alarm per player and hour")

        -- 31 minutes later the first gain left the window; the player is under the limit again.
        time += 31 * 60
        store.apply(ALICE, shared.earn, 10000)
        expect.equal(#warnings, 1, "26000 in the last hour")
        -- An hour after the alarm, a new burst gives a new one.
        time += 60 * 60
        store.apply(ALICE, shared.earn, 60000)
        expect.equal(#warnings, 2)
        expect.equal(warnings[2], `{ALICE} gained 60000 coins in the last hour (limit 50000): Coins.earn (game) 60000`)
        expect.equal(world.failures, {})
    end)

    spec.test("the alarm names where the value came from, a gift with the record it came from", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local give = giftToFriend(store, shared.coins)
        local warnings: { string } = {}
        local roblox = fakeRoblox(services, {}, {}, warnings)
        watchValueFlow(store, shared.coins, roblox, function(): number
            return os.time()
        end, Transactions.create(store))
        assert(store.loadAsync(ALICE).ok and store.loadAsync(BOB).ok, "loaded")
        store.apply(ALICE, shared.earn, 60000)
        give(ALICE, BOB, 55000, function() end)
        world.advance(60)

        expect.equal(#warnings, 2, "the sender gained 60000 in the hour, the receiver 55000")
        local line = ""
        for _, text in warnings do
            if string.find(text, `{BOB} gained`, 1, true) ~= nil then
                line = text
            end
        end
        local name = store.nameOf(ALICE)
        expect.truthy(string.find(line, `{BOB} gained 55000 coins`, 1, true) ~= nil, line)
        expect.truthy(string.find(line, "Coins.receive (credit from", 1, true) ~= nil, line)
        expect.truthy(string.find(line, name.key, 1, true) ~= nil, `{line} names {name.key}`)
        expect.equal(world.failures, {})
    end)

    spec.test("past ten alarms in a minute the webhook gets one line that says so", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local posts: { Post } = {}
        local warnings: { string } = {}
        local roblox = fakeRoblox(services, {}, posts, warnings)
        watchValueFlow(store, shared.coins, roblox, function(): number
            return os.time()
        end, Transactions.create(store))
        for player = ALICE, ALICE + 11 do
            assert(store.loadAsync(player).ok, "loaded")
            store.apply(player, shared.earn, 60000)
        end
        expect.equal(#warnings, 12, "every alarm is in the console")
        expect.equal(#posts, 11, "ten alarms, then the line that says the rest is in the console")
        expect.truthy(string.find(posts[11].body, "more alarms this minute", 1, true) ~= nil, posts[11].body)
        expect.equal(world.failures, {})
    end)

    spec.test("a suspect is read wherever they are, with their trades, nothing written", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local shared = declareCoins(store)
        local transactions = Transactions.create(store)
        local recipe = watchValueFlow(store, shared.coins, fakeRoblox(services, {}, {}, {}), function(): number
            return os.time()
        end, transactions)
        assert(store.loadAsync(ALICE).ok and store.loadAsync(GONE).ok, "loaded")
        store.apply(ALICE, shared.earn, 70)
        expect.equal(recipe.checkSuspect(ALICE), { balance = 70, heldElsewhere = false, trades = {} })

        -- Alice pays 20 coins to another player in a trade; a second trade asks more than she has.
        local paid = transactions.transact({
            transactions.step(ALICE, shared.spend, 20),
            transactions.step(GONE, shared.earn, 20),
        })
        world.advance(5)
        expect.equal(paid.result(), { ok = true })
        local refused = transactions.transact({
            transactions.step(ALICE, shared.spend, 500),
            transactions.step(GONE, shared.earn, 500),
        })
        expect.equal(refused.status(), "failed", "refused with nothing written: no outcome to keep")
        expect.equal(
            recipe.checkSuspect(ALICE),
            { balance = 50, heldElsewhere = false, trades = { `{paid.id} applied` } }
        )

        -- Another server holds Bob: this one reads what it last saved.
        local other = Kura.createStore({ services = world.server("b"), storeName = "docs" })
        local otherCoins = declareCoins(other)
        assert(other.loadAsync(BOB).ok, "loaded")
        other.apply(BOB, otherCoins.earn, 40)
        assert(other.saveAsync(BOB) == "Saved", "saved")
        expect.equal(recipe.checkSuspect(BOB), { balance = 40, heldElsewhere = true, trades = {} })
        expect.equal(recipe.checkSuspect(1234567899), nil, "no record")
        expect.equal(world.failures, {})
    end)
end
