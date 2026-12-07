-- Recipes page, "Watch the flow of value": every change of a valuable sent to the economy events
-- of AnalyticsService, an alarm on what one player gains in an hour, and the look at a suspect.
-- The Roblox globals come in one table, `any` for `game` and `task`: the standard platform the
-- analysis runs on knows no Roblox type. `now` stands for `os.time`, which the spec moves.
-- `transactions` is the trades module of the game, created on `store`.
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions")

type Globals = { game: any, task: any, Enum: RobloxEnums, warn: (text: string) -> () }

return function(
    store: Kura.Store,
    coins: Kura.Slice<{ balance: number }>,
    globals: Globals,
    now: () -> number,
    transactions: Transactions.Transactions
)
    local game, task, Enum, warn = globals.game, globals.task, globals.Enum, globals.warn
    --- page
    --- piece flow
    type Entry = {
        player: unknown,
        flow: unknown,
        currency: string,
        amount: number,
        ending: number,
        kind: string,
        sku: string,
    }
    local Players = game:GetService("Players")
    local AnalyticsService = game:GetService("AnalyticsService")
    -- The valuables to follow: five at most, the limit of the dashboard.
    local CURRENCIES: { [string]: boolean } = { coins = true }
    -- Where a change comes from, as a transaction type. Kura tells it in `origin`.
    local KIND_OF_ORIGIN: { [string]: string } = {
        game = "Gameplay",
        receipt = "IAP", -- a developer product, granted
        credit = "Transfer", -- value that arrived from another record: a gift, a trade
        debit = "Transfer", -- value that left for another record
        restore = "Transfer", -- an item given back to its owner
        order = "Order", -- a support order, or a reward placed for an absent player
    }
    -- An operation of the game that says more than "Gameplay".
    local KIND_OF_OPERATION: { [string]: string } = { ["Coins.spend"] = "Shop" }

    -- Ten seconds of changes become one call per player, currency, direction, type and operation:
    -- AnalyticsService takes 120 + 20 x players calls a minute, all event types together.
    local pending: { [string]: Entry } = {}
    local scheduled = false
    local function flush()
        scheduled = false
        for key, entry in pending do
            pending[key] = nil
            -- The engine may refuse a call: the next ones go on.
            pcall(
                AnalyticsService.LogEconomyEvent,
                AnalyticsService,
                entry.player,
                entry.flow,
                entry.currency,
                entry.amount,
                entry.ending,
                entry.kind,
                entry.sku
            )
        end
    end
    game:BindToClose(flush)

    -- After every operation that changed something, whoever asked for it and wherever it came from.
    store.signals.applied.connect(function(event)
        local player = if type(event.id) == "number" then Players:GetPlayerByUserId(event.id) else nil
        if player == nil then
            return
        end
        for currency, delta in event.deltas do
            if not CURRENCIES[currency] or delta == 0 then
                continue
            end
            local gain = delta > 0
            local kind = KIND_OF_OPERATION[event.operation] or KIND_OF_ORIGIN[event.origin]
            local key = `{event.id}/{currency}/{gain}/{kind}/{event.operation}`
            local entry = pending[key]
            if entry == nil then
                local created: Entry = {
                    player = player,
                    flow = if gain then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
                    currency = currency,
                    amount = 0,
                    ending = 0,
                    kind = kind,
                    sku = event.operation, -- one per operation: the dashboard keeps 100
                }
                pending[key] = created
                entry = created
            end
            entry.amount += math.abs(delta) -- always positive: the flow gives the direction
            entry.ending = event.balances[currency] -- the balance after the last change summed in this call
            if not scheduled then
                scheduled = true
                task.delay(10, flush)
            end
        end
    end)
    --- end piece
    --- piece alarm
    type Source = { name: string, amount: number }
    type Window = { minutes: { [number]: { [string]: number } }, alarmedAt: number? }
    local HttpService = game:GetService("HttpService")
    local WEBHOOK_URL = "https://example.com/your-webhook" -- yours: a Discord or Guilded webhook, your server
    local PER_MINUTE = 10
    -- Yours, per currency: more than a player can really gain in an hour.
    local LIMIT_PER_HOUR: { [string]: number } = { coins = 50000 }
    local clock = now -- shown: local clock = os.time

    -- The console always, the webhook ten a minute at most: the path of the problem signal.
    local minute, sent = -1, 0
    local function tell(text: string)
        warn(text)
        local thisMinute = math.floor(clock() / 60)
        if thisMinute ~= minute then
            minute, sent = thisMinute, 0
        end
        sent += 1
        if sent == PER_MINUTE + 1 then
            text = "more alarms this minute: see the server console"
        elseif sent > PER_MINUTE then
            return
        end
        task.spawn(function()
            pcall(HttpService.PostAsync, HttpService, WEBHOOK_URL, HttpService:JSONEncode({ content = text }))
        end)
    end

    -- The three biggest sources, as "Coins.earn (game) 30000, Coins.receive (credit from ...) 25000".
    local function biggest(sources: { [string]: number }): string
        local list: { Source } = {}
        for name, amount in sources do
            table.insert(list, { name = name, amount = amount })
        end
        table.sort(list, function(a: Source, b: Source)
            return a.amount > b.amount
        end)
        local parts: { string } = {}
        for index = 1, math.min(3, #list) do
            parts[index] = `{list[index].name} {list[index].amount}`
        end
        return table.concat(parts, ", ")
    end

    -- Per player and currency, the gains of each minute of the last hour, by source.
    local windows: { [Kura.Id]: { [string]: Window } } = {}
    store.signals.applied.connect(function(event)
        for currency, delta in event.deltas do
            local limit = LIMIT_PER_HOUR[currency]
            if limit == nil or delta <= 0 then
                continue
            end
            local ofPlayer: { [string]: Window } = windows[event.id] or {}
            windows[event.id] = ofPlayer
            local window: Window = ofPlayer[currency] or { minutes = {} }
            ofPlayer[currency] = window
            local thisMinute = math.floor(clock() / 60)
            local from = if event.counterpart ~= nil then ` from {event.counterpart}` else ""
            local source = `{event.operation} ({event.origin}{from})`
            local bucket: { [string]: number } = window.minutes[thisMinute] or {}
            window.minutes[thisMinute] = bucket
            bucket[source] = (bucket[source] or 0) + delta

            -- The sum of the last hour; older minutes are forgotten.
            local total = 0
            local sources: { [string]: number } = {}
            for at, bySource in window.minutes do
                if at <= thisMinute - 60 then
                    window.minutes[at] = nil
                    continue
                end
                for name, amount in bySource do
                    total += amount
                    sources[name] = (sources[name] or 0) + amount
                end
            end
            -- One alarm per player and currency in an hour, not one per change above the limit.
            local alarmedAt = window.alarmedAt
            if total > limit and (alarmedAt == nil or alarmedAt <= thisMinute - 60) then
                window.alarmedAt = thisMinute
                tell(`{event.id} gained {total} {currency} in the last hour (limit {limit}): {biggest(sources)}`)
            end
        end
    end)
    -- A player who leaves takes their windows with them.
    store.signals.released.connect(function(id)
        windows[id] = nil
    end)
    --- end piece
    --- piece check
    type Suspect = { balance: number, heldElsewhere: boolean, trades: { string } }
    -- The suspect named by an alarm: their coins now and their last trades, from reads of their
    -- key, nothing written, wherever they play.
    local function checkSuspect(userId: number): Suspect?
        local view = store.viewAsync(userId)
        if not view.ok or not view.value.exists then
            return nil
        end
        local data = view.value.read(coins)
        if data == nil then
            return nil
        end
        -- The trades the record remembers, the oldest first: "<trade id> applied" or "aborted".
        local trades: { string } = {}
        local listed = transactions.listAsync(userId)
        if listed.ok then
            for _, trade in listed.value.resolved do
                table.insert(trades, `{trade.id} {trade.outcome}`)
            end
        end
        return { balance = data.balance, heldElsewhere = view.value.held, trades = trades }
    end
    --- end piece
    --- end
    return { checkSuspect = checkSuspect, flush = flush }
end
