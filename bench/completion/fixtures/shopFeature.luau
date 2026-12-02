-- A game feature written the way a developer writes it against the public API, with no annotation
-- on anything the library hands out (requirement A16). `lune run completion` asks luau-lsp, under
-- both type solvers, what a developer sees at each mark: a block comment holding `@` and a name
-- asks for completion there, with the word after it not typed yet; one holding `@name=text` makes
-- a version of its line that must or must not be a type error. The expectations are in
-- `completionCases.luau`. Analysed, never run; stylua leaves this folder alone, since it would
-- move the marks.
local PlayerData = require("../../../src")

export type Coins = { balance: number, history: { number } }
type Item = { kind: string, level: number }
type Gear = { equipped: string?, slots: number }
type Guild = { bank: number, members: { [string]: boolean } }

local NO_COINS: Coins = { balance = 0, history = {} }
local NO_GUILD: Guild = { bank = 0, members = {} }

return function(services: PlayerData.Services, userId: number)
    local playerData = PlayerData.createPlayerData({
        services = services,
        game = "mygame",
        dataVersion = 1,
        --[[@config.options]]strictUpdates = true,
    })
    local _signals = playerData.--[[@playerData]]signals

    -- A slice: a key and a default. Its total is declared on its handle.
    local coinsSlice = playerData.slice({
        key = "coins",
        default = NO_COINS,
        --[[@slice.options]]maxBytes = 4000,
    })
    coinsSlice.total("coins", function(data)
        return data.--[[@total.data]]balance
    end)
    local _key = coinsSlice.--[[@slice.handle]]key

    -- A slice typed by its default alone, and its unique items.
    local inventorySlice = playerData.slice({ key = "inventory", default = { items = {} :: { [string]: Item } } })
    inventorySlice.uniques(function(data)
        local held: { [string]: boolean } = {}
        for id in data.--[[@uniques.data]]items do
            held[id] = true
        end
        return held
    end)

    -- A slice whose type is named at the call: its default needs no typed local and may leave out
    -- an optional field.
    local gearSlice = playerData.slice<<Gear>>({ key = "gear", default = { slots = 4 } })
    local _withOptional = playerData.slice<<Gear>>({ key = "gearFull", --[[@gear.optional=default = { slots = 4, equipped = "sword" } })]]default = { slots = 4 } })
    local _wrongType = playerData.slice<<Gear>>({ key = "gearWrong", --[[@gear.wrong=default = { slots = "four" } })]]default = { slots = 4 } })
    local _missing = playerData.slice<<Gear>>({ key = "gearMissing", --[[@gear.missing=default = { equipped = "sword" } })]]default = { slots = 4 } })
    gearSlice.total("slots", function(data)
        return data.--[[@gear.data]]slots
    end)

    -- Operations: only the arguments are annotated, since nothing else says what they are.
    local earn = coinsSlice.operation({
        name = "Coins.earn",
        --[[@operation.options]]category = "Gameplay",
        run = function(data, amount: number)
            local history = table.clone(data.--[[@earn.data]]history)
            table.insert(history, amount)
            return { balance = data.balance + amount, history = history }, data.balance + amount
        end,
    })
    -- An operation that can refuse also states its results: LuauSolverV2 types the results of a
    -- function from its first `return`, and `nil` there is not a `Coins` (design 9.4).
    local spend = coinsSlice.operation({
        name = "Coins.spend",
        category = "Shop",
        run = function(data, amount: number)--[[@spend.bare=]]: (Coins?, number)
            local _first = data.history--[[@history]][1]
            local _typo = data.--[[@typo.data=balanse]]balance
            if data.--[[@spend.data]]balance < amount then
                return nil, data.balance
            end
            return { balance = data.balance - amount, history = data.history }, data.balance - amount
        end,
    })
    local addItem = inventorySlice.operation({
        name = "Inventory.add",
        run = function(data, args: { id: string, kind: string })
            local items = table.clone(data.--[[@addItem.data]]items)
            local item: Item = { kind = args.kind, level = 1 }
            items[args.id] = item
            return { items = items }, item
        end,
    })

    -- A slice stored through a codec built from its default.
    local DEFAULT_HOME = { spawn = { x = 0, y = 0, z = 0 }, lamps = 0 }
    local homeSlice = playerData.slice({
        key = "home",
        default = DEFAULT_HOME,
        codec = PlayerData.codecs.record(DEFAULT_HOME, {}),
    })

    -- Using them.
    local coins = playerData.read(userId, coinsSlice)
    if coins ~= nil then
        local _balance = coins.--[[@read]]balance
        local _wrong = coins.--[[@typo.read=balanse]]balance
    end
    local home = playerData.read(userId, homeSlice)
    if home ~= nil then
        local _spawn = home.--[[@home.read]]spawn
    end
    local viewed = playerData.viewAsync(userId)
    if viewed.ok then
        local seen = viewed.value.read(coinsSlice)
        if seen ~= nil then
            local _seen = seen.--[[@view.read]]balance
        end
        local held = viewed.value.info
        local holder = if held ~= nil then held.holder else nil
        if holder ~= nil then
            local _server = holder.--[[@view.holder]]server
        end
    end
    local info = playerData.info(userId)
    if info ~= nil then
        local _sessions = info.--[[@info]]sessions
        local _away = info.--[[@info.away]]awaySeconds
    end
    playerData.signals.loaded.connect(function(_id, isNew, sessions)
        local _first: boolean = isNew
        local _count: number = sessions
    end)
    local paid = playerData.apply(userId, spend, 10)
    local _ok = paid.--[[@result]]ok
    if paid.ok then
        local _left = paid.--[[@result.ok]]value
        local _after = paid.data.--[[@apply.data]]balance
    else
        local _why = paid.--[[@result.refused]]reason
        local _notConfirmed = paid.reason == --[[@reason.typo="NotConfirmd"]]"NotConfirmed"
        local _known: PlayerData.Reason = --[[@reason.unknown="NotConfirmd"]]paid.reason
    end
    local added = playerData.apply(userId, addItem, { id = "sword-00f3", kind = "sword" })
    if added.ok then
        local _kind = added.value.--[[@result.value]]kind
    end
    -- The calls bound to one player: no id to pass, and the values keep their types.
    local me = playerData.forPlayer({ UserId = userId })
    local mine = me.--[[@forPlayer]]read(coinsSlice)
    if mine ~= nil then
        local _mine = mine.--[[@forPlayer.read]]balance
    end
    local spentByMe = me.apply(spend, 1)
    if spentByMe.ok then
        local _left = spentByMe.data.--[[@forPlayer.data]]balance
    end
    local _earned = playerData.apply(userId, earn, --[[@wrong.args="ten")]]10)
    -- An operation with no arguments (A25): applied with none, its result and data typed.
    local claim = coinsSlice.action({
        name = "Coins.claimDaily",
        -- Once per record, for good (A26): a second claim is refused with "Duplicate".
        marker = function()
            return --[[@marker.type=1]]"Welcome"
        end,
        run = function(data)
            return { balance = data.--[[@action.data]]balance + 100, history = data.history }, 100
        end,
    })
    local claimed = playerData.apply(userId, claim)
    if claimed.ok then
        local _gained: number = claimed.value + claimed.data.--[[@action.result]]balance
    end
    local _twice = playerData.apply(userId, claim, --[[@action.args=5)]]nil)
    local _mineToo = me.apply(claim)
    -- The last word of the game before each save of a record, through the normal calls (A27).
    playerData.beforeSave(function(id, last)
        if last then
            playerData.apply(id, earn, 1)
        end
    end)
    -- Several steps: a refusal names the step that refused, and why, typed by its cause.
    local both = playerData.applyAll({ playerData.step(userId, earn, 1), playerData.step(userId, spend, 2) })
    if not both.ok then
        local refusedStep = both.step
        if refusedStep ~= nil then
            local _index = refusedStep.--[[@steps.refusal]]index
            local cause = refusedStep.cause
            if cause.kind == "failed" then
                local _stack = cause.failure.--[[@steps.failure]]traceback
            end
        end
    end
    local raised = coinsSlice.update(userId, function(data)
        return { balance = data.--[[@update.data]]balance + 1, history = data.history }
    end)
    if raised.ok then
        local _history = raised.value.--[[@update.value]]history
    end
    -- A teleport through the library: the refusal is a reason of the same union.
    local sent = playerData.teleportAsync(userId, function() end)
    if not sent.ok then
        local _stopped = sent.--[[@teleport.refused]]reason
    end
    local _teleport = playerData.teleportAsync(userId, --[[@teleport.wrong="place")]]function() end)

    -- The receipts module, from the same entry: the grant of a product is an operation.
    local receipts = PlayerData.createReceipts(playerData)
    receipts.handle(1234567890, earn, function(receipt)
        return receipt.--[[@receipt.info]]CurrencySpent or 10
    end)
    receipts.handle(1234567891, earn, function(_)
        return --[[@receipt.wrong="ten"]]10
    end)
    local _process = receipts.--[[@receipts]]process
    -- The transfers module: a transfer that has not left is taken back (T3, design 32.5).
    local inbox = PlayerData.createInbox(playerData)
    local withdrawn = inbox.--[[@inbox]]withdraw(userId, "player/u1234567891#1")
    if not withdrawn.ok then
        local _late = withdrawn.--[[@withdraw.refused]]reason
    end
    -- The game-pass module: the status of a pass told at once and on each change (T7, design 32.5).
    local passes = PlayerData.createGamePasses(playerData, {
        passes = { vip = 1234567 },
        check = function(_, _)
            return { owned = false, active = false }
        end,
    })
    local stopPasses = passes.--[[@passes]]observe(userId, "vip", function(status, active)
        local _unlocked = active and status == "Owned"
    end)
    stopPasses()
    -- A product bought for another player, over the receipts and the inbox (A33).
    local gifts = PlayerData.createGifts(playerData, receipts, inbox)
    local _intended = gifts.--[[@gifts]]intended
    local ready = gifts.prepareAsync(userId, 1234567892, --[[@gifts.wrong="ten")]]1234567893)
    if not ready.ok then
        local _why = ready.--[[@gifts.refused]]reason
    end
    -- Support orders on a record held anywhere or by nobody, applied once by its owner (design 33.1).
    local orders = PlayerData.createOrders(playerData)
    local placed = orders.--[[@orders]]place(userId, { kind = "apply", by = "support", operation = "Admin.giveCoins", args = 100 }, "ticket-1")
    if not placed.ok then
        local _refused = placed.--[[@orders.refused]]reason
    end
    local _held = orders.place(userId, { kind = --[[@orders.kind="freeze", by = "support" }, "ticket-2")]]"hold", by = "support" }, "ticket-2")
    local function _show(view: PlayerData.OrdersView)
        local _pending = view.--[[@orders.view]]pending
    end
    -- A guild every server writes (design 34): its operations run on the guild, the player's side
    -- moves the coins with an intent in the record.
    local guilds = PlayerData.createShared(playerData, {
        kind = "guild",
        default = NO_GUILD,
        --[[@shared.options]]flushSeconds = 6,
    })
    local deposit = guilds.operation({
        name = "Guild.deposit",
        run = function(guild, amount: number)
            guild.--[[@shared.run]]bank += amount
            return guild, nil
        end,
    })
    guilds.withPlayer(deposit, {
        take = spend,
        --[[@shared.side]]giveBack = earn,
    })
    local deposited = guilds.--[[@shared]]applyFor(userId, "guild-1", deposit, 50)
    local _wrongArgs = guilds.applyFor(userId, "guild-1", deposit, --[[@shared.wrong="fifty")]]50)
    local guild = guilds.read("guild-1")
    if guild ~= nil then
        local _bank = guild.--[[@shared.read]]bank
    end
    local settled = deposited.await()
    if not settled.ok then
        local _why = settled.--[[@shared.refused]]reason
    end

    local stopListening = coinsSlice.changed(function(_, new, old, operation)
        local _moved = new.--[[@changed.new]]balance - old.balance
        local _by = operation
    end)
    local stopCollecting = coinsSlice.beforeSave(function(_, data)
        return { balance = data.--[[@beforeSave.data]]balance, history = {} }
    end)
    local stopAllowing = coinsSlice.allow(function(request)
        return if request.--[[@allow.request]]origin == "debit" then "Closed" else nil
    end)
    local stopObserving = coinsSlice.observe(function(_, value)
        local _shown = value.--[[@observe.value]]balance
    end)
    -- Why a session ended (A30): a union of literals in the listener, and the two a game may give.
    local stopReleased = playerData.signals.released.connect(function(_, _how, reason)
        local _gone = reason == --[[@end.typo="Leftt"]]"Left"
    end)
    stopReleased()
    local releasing = playerData.sessionOf(userId)
    if releasing ~= nil then
        playerData.releaseAsync(releasing, --[[@release.wrong="Shutdown")]]"Left")
    end
    -- The shutdown, told to the game (E4): the signals, and the flag.
    local closingSignal = playerData.signals.--[[@signals]]closing
    local stopClosing = closingSignal.connect(function()
        local _closing: boolean = playerData.closing()
    end)
    stopClosing()
    -- Where the record stands on this server (A29): two unions of literals, annotated, since the
    -- old solver widens the literals a call gives to an unannotated local.
    local recordState: PlayerData.RecordState, loadPhase: PlayerData.LoadPhase? = playerData.state(userId)
    local _loading = recordState == --[[@state.typo="Loadin"]]"Loading"
    local _waiting = loadPhase == --[[@phase.typo="Wait"]]"Waiting"
    -- The health of the data stores (A32): a closed union.
    local _health: PlayerData.Health = --[[@health.unknown="Healty"]]playerData.health()
    local _outage: PlayerData.Health = --[[@health.known="Outage"]]playerData.health()
    -- What the game sees of the saves of a record (A32).
    local saves = playerData.saveInfo(userId)
    if saves ~= nil then
        local _dirty = saves.--[[@saveInfo]]dirty
    end
    return stopListening, stopCollecting, stopAllowing, stopObserving
end
