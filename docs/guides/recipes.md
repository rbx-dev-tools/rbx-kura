# Recipes

What a game does every day, each in a few lines. Every block on this page is analysed under both Luau type solvers and run by the specs of the library.

A recipe is a function that takes what it needs, or a few lines of your server script. In both, `playerData` is your instance, `PlayerData` the module, `coins`, `earn` and `spend` the slice and the operations of [the setup](#the-setup), and `game` and `task` the engine's. Call each once, with your other declarations, **before any player is loaded**.

## The setup

The recipes start from a slice of coins that are value, with an operation that earns and one that spends:

<!-- example: recipes/coins -->
```luau
type Coins = { balance: number }

local function declareCoins(playerData: PlayerData.PlayerData)
    local coins = playerData.slice<<Coins>>({ key = "coins", default = { balance = 0 }, studio = { balance = 10000 } })
    -- Coins are value: lowering this total is a move of value, which an operation does.
    coins.total("coins", function(data)
        return data.balance
    end)
    local earn = coins.operation({
        name = "Coins.earn",
        category = "Gameplay",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    -- An operation that can refuse states its results: nil refuses, the second value says why.
    local spend = coins.operation({
        name = "Coins.spend",
        category = "Shop",
        run = function(data, amount: number): (Coins?, number)
            if amount <= 0 or data.balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })
    return { coins = coins, earn = earn, spend = spend }
end
```

## Daily reward

<!-- example: recipes/dailyReward -->
```luau
return function(playerData: PlayerData.PlayerData, earn: PlayerData.Operation<number, number>)
    local daily = playerData.slice({ key = "daily", default = { lastDay = 0 } })
    -- The day is an argument: an operation never reads a clock.
    local claim = daily.operation({
        name = "Daily.claim",
        run = function(data, today: number): ({ lastDay: number }?, string?)
            if data.lastDay >= today then
                return nil, "AlreadyClaimed"
            end
            return { lastDay = today }, nil
        end,
    })
    return function(userId: number): PlayerData.Result<{ unknown }>
        -- "Now" is a stamp of the data store service, never `os.time()`: the stamp of this load.
        local info = playerData.info(userId)
        local now = if info ~= nil then info.loaded or info.updated else nil
        if now == nil then
            return { ok = false, reason = "NotLoaded", detail = "the record has no stamp yet" }
        end
        -- All or nothing: the day is marked and the coins arrive, or neither happens.
        return playerData.applyAll({
            playerData.step(userId, claim, now // 86400),
            playerData.step(userId, earn, 100),
        })
    end
end
```

The function it returns refuses a second claim on the same day with `Refused`. A server's clock is never used here: a calendar day needs a date, and the service gives only stamps, so "now" is `info.loaded` (the service's stamp of the write that took the record), or `info.updated` on a first session, and the reward changes at midnight UTC of that stamp. A session that crosses midnight claims again at its next load.

## Offline earnings

<!-- example: recipes/offlineEarnings -->
```luau
local PER_SECOND, MAX_AWAY_SECONDS = 1, 8 * 3600

-- Call it before any player is loaded.
return function(playerData: PlayerData.PlayerData, earn: PlayerData.Operation<number, number>)
    -- At each load, the time away the data store service measured is paid, once per session.
    return playerData.observe(function(userId)
        local info = playerData.info(userId)
        local away = if info ~= nil then info.awaySeconds else nil
        -- Nil on a first visit, or when the record cannot say: nothing is guessed.
        if away ~= nil then
            playerData.apply(userId, earn, math.floor(math.min(away, MAX_AWAY_SECONDS) * PER_SECOND))
        end
        return nil
    end)
end
```

`awaySeconds` comes from two stamps of the data store service, the write that took the record for this session and the last save of the session before, so two servers whose clocks differ by an hour pay the same. It is over the true time away by one renewal period at most (a crash), never under, and `nil` on a first visit or when the record cannot say. Each session is told its own time away, so every second is paid once; a crash before the first save loses the payment with the session, and the next load does not pay it again. See [Time away and offline earnings](../concepts/sessions.md#time-away-and-offline-earnings).

## A first visit

<!-- example: recipes/firstVisit -->
```luau
-- Call it before any player is loaded. `welcome` is the game's: a tutorial, a starter screen.
return function(playerData: PlayerData.PlayerData, welcome: (userId: number, visits: number) -> ())
    return playerData.signals.loaded.connect(function(id, isNew, sessions)
        -- `isNew` is true for the load that created the record, and for no other load.
        if isNew and type(id) == "number" then
            welcome(id, sessions)
        end
    end)
end
```

`isNew` is true for the first player session of a record only: a record played before this version of the library counts its sessions from the number of times it was taken, so an existing player is never welcomed again. `playerData.info(id)` gives the same facts later, with `created` and `updated`, the times of the data store service; a grant that must happen once is still an operation with a `marker` (A26), since a welcome can fail half way.

## Cooldowns

An action a player may repeat only after a wait: a chest once an hour, an emote every ten seconds. The slice holds, per action, the time it is allowed again; an `allow` hook refuses the action with `"Limited"` before it runs, and the action and the start of its wait are one `applyAll`:

<!-- example: recipes/cooldowns -->
```luau
type Cooldowns = { nextAt: { [string]: number } }
type Start = { name: string, at: number }

-- The wait after each guarded operation, in seconds, by its name.
local SECONDS: { [string]: number } = { ["Emotes.wave"] = 10, ["Chests.open"] = 3600 }

-- Call it before any player is loaded. `now` answers seconds on one clock every server shares.
return function(playerData: PlayerData.PlayerData, now: () -> number)
    local cooldowns = playerData.slice<<Cooldowns>>({ key = "cooldowns", default = { nextAt = {} } })
    -- Pure: the time is an argument, never read by the operation.
    local start = cooldowns.operation({
        name = "Cooldowns.start",
        run = function(data, began: Start)
            data.nextAt[began.name] = began.at + (SECONDS[began.name] or 0)
            return data, nil
        end,
    })
    local clear = cooldowns.operation({
        name = "Cooldowns.clear",
        run = function(data, name: string)
            data.nextAt[name] = nil
            return data, nil
        end,
    })

    -- Seconds left before `name` is allowed again, 0 when it is. Never more than the full wait:
    -- a time set by a server whose clock was ahead cannot make a wait longer.
    local function peek(userId: PlayerData.Id, name: string): number
        local held = playerData.read(userId, cooldowns)
        local nextAt = held and held.nextAt[name]
        return if nextAt ~= nil then math.clamp(nextAt - now(), 0, SECONDS[name] or 0) else 0
    end

    -- A guarded operation still waiting is refused with "Limited" before it runs.
    playerData.allow(function(request)
        local name = request.operation
        if name ~= nil and SECONDS[name] ~= nil and peek(request.id, name) > 0 then
            return "Limited"
        end
        return nil
    end)

    -- Applies a guarded operation and starts its wait, all or nothing.
    local function use<A, R>(userId: number, operation: PlayerData.Operation<A, R>, args: A): PlayerData.StepsResult
        return playerData.applyAll({
            playerData.step(userId, operation, args),
            playerData.step(userId, start, { name = operation.name, at = now() }),
        })
    end

    return { peek = peek, use = use, clear = clear }
end
```

`waits.use(userId, openChest, 50)` answers `{ ok = false, reason = "Limited" }` while the chest waits, and changes nothing. `waits.peek(userId, "Chests.open")` gives the seconds left, for a timer on screen. `playerData.apply(userId, waits.clear, "Chests.open")` ends a wait: an admin command, a product that skips it.

**The clock.** The wait is kept in the record, so a player who leaves and joins another server finds it there, and that server compares the stored time with its own `now`. `os.time` differs from one server to another (requirements, section 0), and only the data store service's stamps are one clock for every server. Pass `now` a clock every server shares; with `os.time`, `peek` clamps the wait to its full length, so a server whose clock is behind never makes a wait longer, and one whose clock is ahead shortens it by that offset at most.

## Perks granted and taken back

A perk is a flag a player owns: a faster walk, a title, a lobby room. Granting it and taking it back are both operations, so the [audit](../modules/audit-and-switches.md#audit-events) and `changed` see each one:

<!-- example: recipes/perks -->
```luau
type Perks = { owned: { [string]: boolean } }

-- Call it before any player is loaded.
return function(playerData: PlayerData.PlayerData)
    local perks = playerData.slice<<Perks>>({ key = "perks", default = { owned = {} } })
    -- `data` is a private copy an operation may change in place and return.
    local grant = perks.operation({
        name = "Perks.grant",
        category = "Perks",
        run = function(data, perk: string): (Perks?, string?)
            if data.owned[perk] then
                return nil, "AlreadyOwned"
            end
            data.owned[perk] = true
            return data, nil
        end,
    })
    -- Taken back by an admin, a refund or the end of an event: an operation too, so the audit
    -- and `changed` see it.
    local revoke = perks.operation({
        name = "Perks.revoke",
        category = "Perks",
        run = function(data, perk: string): (Perks?, string?)
            if not data.owned[perk] then
                return nil, "NotOwned"
            end
            data.owned[perk] = nil
            return data, nil
        end,
    })
    local function has(userId: number, perk: string): boolean
        local held = playerData.read(userId, perks)
        return held ~= nil and held.owned[perk] == true
    end
    return { grant = grant, revoke = revoke, has = has }
end
```

`playerData.apply(userId, perks.grant, "vip")` refuses a perk the player owns with the detail `"AlreadyOwned"`, and `revoke` one they do not own with `"NotOwned"`; nothing changes then. A perk that comes with a game pass belongs to the [game-pass module](../modules/game-passes.md), which never stores what a free trial unlocks. A perk sold as a developer product is a grant of the [receipts module](../modules/receipts.md), which must never refuse for good: give a player who owns the perk already something else instead.

## A purchase in a shop

<!-- example: recipes/shopPurchase -->
```luau
local PRICES: { [string]: number } = { sword = 100, shield = 80 }

return function(playerData: PlayerData.PlayerData, spend: PlayerData.Operation<number, number>)
    local bag = playerData.slice({ key = "bag", default = { items = {} :: { [string]: string } } })
    local add = bag.operation({
        name = "Bag.add",
        category = "Shop",
        run = function(data, item: { id: string, kind: string }): ({ items: { [string]: string } }?, string?)
            if data.items[item.id] ~= nil then
                return nil, "AlreadyOwned"
            end
            data.items[item.id] = item.kind -- `data` is a private copy
            return data, nil
        end,
    })
    return function(userId: number, itemId: string, kind: string): string
        local price = PRICES[kind]
        if price == nil then
            return "No such item."
        end
        local bought = playerData.applyAll({
            playerData.step(userId, spend, price),
            playerData.step(userId, add, { id = itemId, kind = kind }),
        })
        local refused = if not bought.ok and bought.reason == "Refused" then "You cannot buy this." else "Try again."
        return if bought.ok then "Bought." else refused
    end
end
```

`applyAll` runs both steps on one player, all or nothing. If the items exist once (a numbered pet, a unique skin), declare them with [`bag.uniques`](../modules/transfers.md) so the library can follow each id.

## A developer product

<!-- example: recipes/developerProduct -->
```luau
local COINS_500 = 1234567890 -- the id of your developer product

local receipts = PlayerData.createReceipts(playerData) -- before any player is loaded
local purchase = coins.operation({
    name = "Coins.purchase",
    category = "Purchase",
    run = function(data, amount: number)
        return { balance = data.balance + amount }, data.balance + amount
    end,
})
-- The coins and the purchase id are saved in the same write.
receipts.handle(COINS_500, purchase, function(_receipt)
    return 500
end)

game:GetService("MarketplaceService").ProcessReceipt = function(receiptInfo)
    -- "PurchaseGranted" once that write is saved, else "NotProcessedYet": Roblox asks again.
    return Enum.ProductPurchaseDecision[receipts.process(receiptInfo)]
end
```

More in [Receipts](../modules/receipts.md).

## A gift to a friend

<!-- example: recipes/giftToFriend -->
```luau
-- Call it before any player is loaded.
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>)
    local inbox = PlayerData.createInbox(playerData)
    local give = coins.operation({
        name = "Coins.give",
        run = function(data, gift: { amount: number }): ({ balance: number }?, nil)
            local left = data.balance - gift.amount
            return if gift.amount > 0 and left >= 0 then { balance = left } else nil, nil
        end,
    })
    local receive = coins.operation({
        name = "Coins.receive",
        run = function(data, gift: { amount: number })
            return { balance = data.balance + gift.amount }, nil
        end,
    })
    local coinGift = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })

    return function(fromId: number, toId: number, amount: number, tell: (message: string) -> ())
        local sent = inbox.send(fromId, toId, coinGift, { amount = amount }) -- never yields
        sent.settled(function(result)
            -- "unresolved": the coins have left and will arrive later. Never give them back.
            local unsent = if sent.status() == "unresolved" then "On its way." else "Not sent."
            tell(if result.ok then "Delivered." else unsent)
        end)
    end
end
```

More in [Transfers](../modules/transfers.md): the friend may be offline or on another server.

## An admin gives coins

<!-- example: recipes/adminGive -->
```luau
return function(playerData: PlayerData.PlayerData, coins: PlayerData.Slice<{ balance: number }>)
    local giveCoins = coins.operation({
        name = "Admin.giveCoins", -- named, so the order names it and the audit shows it
        category = "Admin",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local orders = PlayerData.createOrders(playerData) -- before the first load
    -- Yields. Check who asks before calling it. The ticket id makes a retry safe.
    return function(userId: number, amount: number, ticket: string): string
        local placed = orders.apply(userId, ticket, giveCoins, amount, { by = "support" })
        if not placed.ok then
            -- "Duplicate": this ticket is in the record already, from an earlier try.
            if placed.reason ~= "Duplicate" then
                return `Not given: {placed.reason}. Try again with the same ticket.`
            end
        end
        return "Given: at the player's next load, or their server's next save."
    end
end
```

The call takes no session and no lock: one conditional write adds the order to the player's record, wherever the player is, and whoever holds the record applies it once, by the operation it names, in the same write that removes it. A player who never played gets a record that waits for them. A hold, a lift and refunds go through the same call: see [Orders](../modules/orders.md). A support bot or a web service with no Roblox server places the same order with `lune run order` over Open Cloud: see [Placing an order from outside the game](../modules/orders.md#placing-an-order-from-outside-the-game).

## A leaderboard

<!-- example: recipes/leaderboard -->
```luau
local board = game:GetService("DataStoreService"):GetOrderedDataStore("coinsBoard")
-- The latest balance of each player since the last flush: one write per player per minute.
local waiting: { [number]: number } = {}

-- Fires after every operation that changed something. A plain `update` does not fire it.
playerData.signals.applied.connect(function(event)
    local userId, balance = event.id, event.balances.coins -- the total named "coins"
    if type(userId) == "number" and balance ~= nil then
        waiting[userId] = balance
    end
end)

task.spawn(function()
    while true do
        task.wait(60)
        local batch = waiting
        waiting = {}
        for userId, balance in batch do
            pcall(board.SetAsync, board, tostring(userId), balance)
        end
    end
end)
```

`applied` tells you each operation that changed something, with the totals after it, so no record is read to feed the board. It does not fire at a load nor for a plain `update`. An ordered data store is yours: name it per environment if Studio must not write the production board.

## A display on the client

The server sends the value at the load, at each change, and when the client asks:

<!-- example: recipes/clientDisplay -->
```luau
local Players = game:GetService("Players")
local remote = game:GetService("ReplicatedStorage").CoinsChanged -- a RemoteEvent

local function show(userId: PlayerData.Id, balance: number)
    local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
    if player ~= nil then
        remote:FireClient(player, balance)
    end
end

-- Every change after the load.
coins.changed(function(userId, new)
    show(userId, new.balance)
end)
-- The value at the load, which fires no `changed`.
playerData.observe(function(userId)
    local held = playerData.read(userId, coins)
    if held ~= nil then
        show(userId, held.balance)
    end
    return nil
end)
-- A client whose scripts started after the load asks for the value once.
remote.OnServerEvent:Connect(function(player)
    local held = playerData.read(player.UserId, coins)
    if held ~= nil then
        show(player.UserId, held.balance)
    end
end)
```

and a LocalScript under the label shows it:

<!-- example: recipes/clientScript -->
```luau
local remote = game:GetService("ReplicatedStorage"):WaitForChild("CoinsChanged")
local label = script.Parent -- a TextLabel

remote.OnClientEvent:Connect(function(balance: number)
    label.Text = tostring(balance)
end)
remote:FireServer() -- ask for the current value
```

The client is only told; it never writes data.

## Settings on any server: the `unlocked` mode

Data with no value (a volume, a language, a key binding) needs no lock: an instance in the [`unlocked` mode](../reference/options.md#mode) loads a record on any server at once, and a player who changes server never waits for it.

<!-- example: recipes/settings -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

type Settings = { music: number, language: string }

return function(services: PlayerData.Services)
    -- A second instance beside the game's, for data with no value: no owner and no lease, so a
    -- player who changes server never waits for it. Its own `game` prefix: an unlocked instance
    -- never takes a record of the session mode.
    local settingsData = PlayerData.createPlayerData({
        services = services,
        game = "mysettings",
        dataVersion = 1,
        mode = "unlocked",
    })
    local settings = settingsData.slice<<Settings>>({
        key = "settings",
        default = { music = 0.5, language = "en" },
    })

    -- Never yields. The last server to save a change of this slice wins.
    local function setMusic(userId: number, volume: number): PlayerData.Reason?
        local changed = settings.update(userId, function(data)
            return { music = math.clamp(volume, 0, 1), language = data.language }
        end)
        return if changed.ok then nil else changed.reason
    end

    return { playerData = settingsData, settings = settings, setMusic = setMusic }
end
```

Two servers may hold the record at the same time; a save writes only the slices its server changed, and the last such save wins per slice. A change can be lost to another server's change of the same slice up to one renewal period after a server hop, and at a crash. The instance refuses anything that moves value (`totals`, `uniques`, receipts, transfers), so keep coins and items in the instance of the `session` mode.

## Reset a player in Studio

Stop the playtest, then in the command bar (the session needs [a universe](studio-and-testing.md#studio-setup)):

<!-- example: recipes/resetStudioPlayer -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

-- The same `game` and `dataVersion` as your `createPlayerData`. The last argument says "this
-- is Studio", so a name of the production stores raises instead of being used.
local name = PlayerData.buildName(
    { game = "mygame", environment = "studio", dataVersion = 1 },
    "player",
    { kind = "player", userId = 1234567890 },
    true
)
game:GetService("DataStoreService"):GetDataStore(name.store):RemoveAsync(name.key)
print("reset", name.store, name.key)
```

The next load finds no record and starts from the `studio` value of each slice. To reset everyone at once, change `dataVersion`.

## Reset or erase a player

An admin resets a player to the defaults with `resetAsync`, and a request to erase a player's data is answered with `eraseAsync`. Both take a record this server holds through its session, or one nobody holds by a quiet load, and refuse with `Held` while the player plays on another server: try again later. A reset keeps the purchase ids and the markers (`marker`), so it never grants a purchase or a starter pack twice.

<!-- example: recipes/eraseOnRequest -->
```luau
-- Yields. Call it from the tool or the webhook handler that receives the request.
local function erasePlayer(playerData: PlayerData.PlayerData, userId: number): string
    -- A player's slots and member records go first, while the profile still lists them.
    local loaded = playerData.loadAsync(userId, nil, "quiet")
    if loaded.ok then
        for _, listed in playerData.listRecords(userId) do
            local erased = playerData.eraseAsync(listed.id)
            if not erased.ok then
                return `Not erased: {erased.reason}, try again later.`
            end
        end
    end
    local erased = playerData.eraseAsync(userId)
    if not erased.ok then
        return `Not erased: {erased.reason}, try again later.` -- "Held": playing on another server
    end
    return "Erased."
end

local function resetPlayer(playerData: PlayerData.PlayerData, userId: number): string
    local reset = playerData.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
```

An erasure writes the erasure mark first, so a server that still believes it holds the record cannot write it back, then removes the key. Roblox's automatic erasure stays the first path: declare the templates of `generateErasureTemplates` ([Several records per player](../reference/api.md#several-records-per-player)); `eraseAsync` is for what a template cannot reach and for the `RightToErasureRequest` webhook.

## A strict shape for a slice

A slice keeps the fields its stored value has, even those its type does not name: a field an old build left, or a newer build added, stays in the value and is saved again. A game that wants one slice closed gives it a strict `validate`. Types are erased at run time, so the validator is the one place that says which fields exist, an optional field (`lastDaily: number?`) and a nested record (`pet`) included. A stored value that fails it refuses the load as `Corrupt`, or as `MigrationFailed` when a step of this load produced it, and is never reset to the default.

<!-- example: recipes/strictShape -->
```luau
type Pet = { name: string, nickname: string? }
type Profile = { balance: number, lastDaily: number?, pet: Pet }

-- Luau refines `type(value) == "table"` to `table`, a type it will neither index nor iterate:
-- the cast says what the check just proved.
local function asTable(value: unknown): { [unknown]: unknown }?
    if type(value) == "table" then
        return value :: { [unknown]: unknown }
    end
    return nil
end

-- A pet: a `name`, an optional `nickname`, and no other field.
local function isPet(value: unknown): boolean
    local pet = asTable(value)
    if pet == nil then
        return false
    end
    for key in pet do
        if key ~= "name" and key ~= "nickname" then
            return false
        end
    end
    return type(pet.name) == "string" and (pet.nickname == nil or type(pet.nickname) == "string")
end

-- A profile: a `balance`, an optional `lastDaily`, a `pet`, and no other field. A load whose
-- stored value fails it is refused as `Corrupt` or `MigrationFailed`, and never reset.
local function isProfile(value: unknown): boolean
    local profile = asTable(value)
    if profile == nil then
        return false
    end
    for key in profile do
        if key ~= "balance" and key ~= "lastDaily" and key ~= "pet" then
            return false
        end
    end
    return type(profile.balance) == "number"
        and (profile.lastDaily == nil or type(profile.lastDaily) == "number")
        and isPet(profile.pet)
end

return function(playerData: PlayerData.PlayerData)
    return playerData.slice<<Profile>>({
        key = "profile",
        default = { balance = 0, pet = { name = "" } },
        validate = isProfile,
    })
end
```

A game may use `t.strictInterface` from the `t` library instead of writing the validator by hand; nothing here runs it, since the repository holds no third-party library. To refuse a slice no build declares, rather than a field, set `unknownSlices = "refuse"` ([options](../reference/options.md#unknownslices)).

## Repair a corrupt record

A load refused as `Corrupt` copied the raw value of the record to a quarantine key before it answered, left the record's own key as it was, and fired `signals.corrupt`. Nothing is ever reset to defaults: report the signal to your monitoring, then an admin reads the copy and either restores a fixed record or erases it.

<!-- example: recipes/repairCorrupt -->
```luau
-- At startup: every refused load is reported to the game's monitoring.
local function watchCorrupt(playerData: PlayerData.PlayerData, report: (message: string) -> ())
    return playerData.signals.corrupt.connect(function(id, detail)
        report(`corrupt record {id}: {detail}`)
    end)
end

-- Yields. From an admin tool: `fix` gets the raw value the load refused and returns the repaired
-- record, or nil to erase the record instead.
local function repairPlayer(
    playerData: PlayerData.PlayerData,
    userId: number,
    fix: (raw: unknown, detail: string) -> unknown?
): string
    local read = playerData.readQuarantineAsync(userId)
    if not read.ok then
        return `Not read: {read.reason}, try again later.`
    elseif read.value == nil then
        return "No copy in quarantine."
    end
    local fixed = fix(read.value.raw, read.value.detail)
    if fixed == nil then
        local erased = playerData.eraseAsync(userId)
        return if erased.ok then "Erased." else `Not erased: {erased.reason}.`
    end
    local restored = playerData.repairCorruptAsync(userId, fixed)
    if not restored.ok then
        return `Not restored: {restored.reason} {tostring(restored.detail)}`
    end
    return "Restored."
end
```

`repairCorruptAsync` writes only a record that loads, and only over a value a load still refuses as `Corrupt`: a record that loads again (fixed by someone else, or by a new build) is never overwritten. The copy is written once per record, whatever the number of loads tried; the key always holds the newest value. `eraseAsync` removes the record and its copy.

## Export a player's data

A request to see one's data is answered with `exportAsync`: every record of the player, the profile then the slots and member records it lists, each slice in its stored form, the plain tables a data store keeps, so `HttpService:JSONEncode` takes it whatever the codecs decode to. It reads and never takes: the player may be playing on any server, and a record held elsewhere gives what that server last saved.

<!-- example: recipes/exportOnRequest -->
```luau
-- Yields. `encode` is `HttpService:JSONEncode` in a game: every slice comes in its stored form,
-- plain tables that JSON holds, whatever its codec decodes to.
local function exportPlayer(playerData: PlayerData.PlayerData, userId: number, encode: (unknown) -> string): string
    local exported = playerData.exportAsync(userId)
    if not exported.ok then
        return `Not exported: {exported.reason}, try again later.` -- "Closing": the server is stopping
    end
    for _, record in exported.value.records do
        if record.status == "refused" then
            -- A record that could not be read: say which, rather than hand over part of the data.
            return `Not exported: {record.id} gave {record.reason}, try again later.`
        end
    end
    return encode(exported.value)
end
```

## Restore a player

When a bug or an exploit spoiled a player's data, an admin brings back the version their record held before it. `listVersionsAsync` gives the times Roblox kept, one per hour; `restoreAsync` reads the version current at the chosen time, migrates it as a load would, and puts it in the record through a session, so no server ever writes over it. The purchase ids and the markers of now stay, so nothing paid or granted once is granted again. A restore never takes a record a server holds: the player leaves first.

<!-- example: recipes/restoreFromVersion -->
```luau
-- Yields. The admin picks a time from the list, then restores the version current then.
local function listTimes(playerData: PlayerData.PlayerData, userId: number): { number }
    local listed = playerData.listVersionsAsync(userId)
    local times: { number } = {}
    if listed.ok then
        for _, version in listed.value do
            if not version.deleted then
                table.insert(times, version.createdMs) -- milliseconds since the Unix epoch
            end
        end
    end
    return times
end

local function restorePlayer(playerData: PlayerData.PlayerData, userId: number, atMs: number): string
    -- A restore replaces what the player plays with: the record must be free on every server.
    local restored = playerData.restoreAsync(userId, atMs)
    if restored.ok then
        return `Restored (save: {restored.value}).`
    elseif restored.reason == "Held" then
        return "Not restored: the player is playing, kick them first."
    end
    return `Not restored: {restored.reason}.` -- "Erased": the key holds nothing now
end
```

A key that holds nothing now is refused with `Erased`, since Roblox's automatic erasure leaves no mark: when you know the player was not erased, pass `{ notErased = true }`.

A restore is also refused with `Busy` while value is on its way in the record: a gift sent and not yet confirmed, a credit waiting in the key, or an undecided trade. The old data would not show the debit of a gift whose credit is still to come. The next session of the player delivers what waits; restore once they left. Roblox keeps one version per key and per UTC hour, so a restore picks an hour, not a moment ([requirements, section 0](../requirements.md#0-platform-constraints)).

## Read a record in Studio

<!-- example: recipes/readStudioRecord -->
```luau
local PlayerData = require(game:GetService("ServerStorage").PlayerData)

-- A place file opened from disk has no universe: give the session the ids of your experience.
game:SetUniverseId(1234567890)
game:SetPlaceId(1234567890)

local name = PlayerData.buildName(
    { game = "mygame", environment = "studio", dataVersion = 1 },
    "player",
    { kind = "player", userId = 1234567890 },
    true
)
local record = game:GetService("DataStoreService"):GetDataStore(name.store):GetAsync(name.key)
-- { format = 2, data = { coins = ..., ... }, meta = { owner = ..., ... } }, or nil
print(name.store, name.key, game:GetService("HttpService"):JSONEncode(record))
```

It reads the record of the `studio` stores, in the stored form: what each codec encodes. A read may be served from the cache for a few seconds.

## Teleport a player

Teleport through the library, so a player is never sent while their data is unsaved, and the destination finds the record free:

<!-- example: recipes/teleport -->
```luau
local result = playerData.teleportAsync(player.UserId, function()
    TeleportService:TeleportAsync(placeId, { player })
end, function()
    return player.Parent == nil -- the player left meanwhile
end)
if not result.ok then
    -- "SaveFailed", "SaveUnknown", "SendFailed"...: the player stays, with a session here
    print("teleport refused:", result.reason)
end
```

The record is saved and released in one write, and your function runs only once that write is confirmed. When the teleport does not happen the player keeps a session here: the same one, or the record loaded again (`bindPlayers` follows it, and loads the record again on `TeleportService.TeleportInitFailed`). `Busy` means a transaction of the player (a trade) was still undecided after a few seconds: nothing was written, try again. Nothing of value goes in `TeleportData`.

**A restart announced ahead of time** needs no code. When `game.ServerRestartScheduled` fires, the library saves every record at once, and again shortly before the announced time. Sessions stay open, since a restart may come late: the real shutdown is handled as any other (`BindToClose`). Move your players when the event fires if you want them elsewhere before it.
