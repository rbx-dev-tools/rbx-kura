-- The steps of `applyAll` (requirements A1, A3, A5, A19): every slice has its new value before any
-- listener of `changed` hears of one, and each slice is told once; an update step (`edit`) keeps
-- every rule of a plain update, mixed with operations in one all or nothing change.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local answerReason = require("../../../bench/libraries/answerReason")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local startInstance = require("../../../bench/spec/startInstance")

type Coins = createCoinsGame.Coins
type Bag = { items: { [string]: boolean } }
type Settings = { volume: number }

local USER = 1234567890
local KEY = "u1234567890"
local NO_COINS: Coins = { balance = 0 }
local NO_ITEMS: Bag = { items = {} }
local QUIET: Settings = { volume = 0.5 }

local function itemsOf(data: Bag): { [string]: boolean }
    return data.items
end

local function withItem(data: Bag, id: string, present: boolean): Bag
    local items = table.clone(data.items)
    if present then
        items[id] = true
    else
        items[id] = nil
    end
    return { items = items }
end

-- The three slices of a profile as the voxel engine keeps them: coins with an amount, an inventory
-- and a bank of unique items under one name, and settings with a validator.
local function declareProfile(store: KuraTypes.Store)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = NO_COINS,
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local inventory = store.slice<<Bag>>({ key = "inventory", default = NO_ITEMS, valuables = { items = itemsOf } })
    local bank = store.slice<<Bag>>({ key = "bank", default = NO_ITEMS, valuables = { items = itemsOf } })
    local settings = store.slice<<Settings>>({
        key = "settings",
        default = QUIET,
        validate = function(value: unknown): boolean
            local fields = asTable(value)
            local volume = if fields ~= nil then fields.volume else nil
            return type(volume) == "number" and volume <= 1
        end,
    })
    return { coins = coins, inventory = inventory, bank = bank, settings = settings }
end

local function reasonOf(result: unknown): string
    return answerReason(result, "none")
end

return function(spec: SpecTypes.Spec)
    spec.test("a listener that changes a slice a later step also changed is not written over", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local store = game.store
        local told: { { new: number, old: number, held: number? } } = {}
        local answering = false
        game.coins.changed(function(_: KuraTypes.Id, new: Coins, old: Coins, operation: string?)
            if operation == nil then
                -- The update this very listener makes.
                return
            end
            table.insert(told, { new = new.balance, old = old.balance, held = game.balance(USER) })
            if not answering then
                answering = true
                -- A bonus given on the first change the listener hears of.
                game.coins.update(USER, function(data: Coins): Coins?
                    return { balance = data.balance + 100 }
                end)
            end
        end)
        store.loadAsync(USER)
        local applied = store.applyAll({
            store.step(USER, game.earn, 5),
            store.step(USER, game.earn, 7),
        })
        expect.equal(applied.ok, true)
        expect.equal(game.balance(USER), 112, "the second step did not write over the listener's change")
        expect.equal(told, {
            { new = 12, old = 0, held = 12 },
        }, "the slice is told once, from before the first step to after the last (A19)")
    end)

    spec.test("an editProfile that changes three slices, one refused, changes nothing", function(expect)
        local started = startInstance("test", nil)
        local store = started.store
        local profile = declareProfile(store)
        local told = 0
        local function count()
            told += 1
        end
        profile.coins.changed(count)
        profile.inventory.changed(count)
        profile.settings.changed(count)
        store.loadAsync(USER)
        local function editProfile(volume: number): KuraTypes.StepsResult
            return store.applyAll({
                store.edit(USER, profile.coins, function(data: Coins): Coins?
                    return { balance = data.balance + 10 }
                end),
                store.edit(USER, profile.inventory, function(data: Bag): Bag?
                    return withItem(data, "pickaxe-1", true)
                end),
                store.edit(USER, profile.settings, function(_: Settings): Settings?
                    return { volume = volume }
                end),
            })
        end
        expect.equal(reasonOf(editProfile(2)), "Invalid", "the settings refuse a volume over 1")
        expect.equal(store.read(USER, profile.coins), NO_COINS, "the coins were not kept")
        expect.equal(store.read(USER, profile.inventory), NO_ITEMS, "nor the item")
        expect.equal(store.read(USER, profile.settings), QUIET)
        expect.equal(told, 0, "nobody was told")

        local edited = editProfile(1)
        expect.equal(reasonOf(edited), "ok")
        expect.equal(
            if edited.ok then edited.value else nil,
            { { balance = 10 }, { items = { ["pickaxe-1"] = true } }, { volume = 1 } } :: { unknown },
            "each update answers the value it leaves"
        )
        expect.equal(told, 3, "each slice told once")
    end)

    spec.test("an edit that returns nil refuses the whole change", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local store = game.store
        store.loadAsync(USER)
        local refused = store.applyAll({
            store.step(USER, game.earn, 5),
            store.edit(USER, game.coins, function(_: Coins): Coins?
                return nil
            end),
        })
        expect.equal(reasonOf(refused), "Refused")
        expect.equal(game.balance(USER), 0, "the operation before it was not kept")
    end)

    spec.test("an update step and an operation on one slice chain, told once", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local store = game.store
        local told: { { new: number, old: number, operation: string? } } = {}
        game.coins.changed(function(_: KuraTypes.Id, new: Coins, old: Coins, operation: string?)
            table.insert(told, { new = new.balance, old = old.balance, operation = operation })
        end)
        store.loadAsync(USER)
        local chained = store.applyAll({
            store.edit(USER, game.coins, function(data: Coins): Coins?
                return { balance = data.balance + 5 }
            end),
            store.step(USER, game.earn, 7),
            store.edit(USER, game.coins, function(data: Coins): Coins?
                return { balance = data.balance * 2 }
            end),
        })
        local results: { unknown } = { { balance = 5 }, 12, { balance = 24 } }
        expect.equal(if chained.ok then chained.value else nil, results)
        expect.equal(game.balance(USER), 24)
        expect.equal(told, { { new = 24, old = 0, operation = nil } }, "the last step was an update")
    end)

    spec.test("an update step that lowers a total raises in tests and needs value free to move live", function(expect)
        local tested = startInstance("test", nil)
        local profile = declareProfile(tested.store)
        tested.store.loadAsync(USER)
        tested.store.applyAll({
            tested.store.edit(USER, profile.coins, function(_: Coins): Coins?
                return { balance = 50 }
            end),
        })
        local lowering = tested.store.edit(USER, profile.coins, function(data: Coins): Coins?
            return { balance = data.balance - 20 }
        end)
        local raised = expect.fails(function()
            tested.store.applyAll({ lowering })
        end)
        expect.truthy(string.find(raised, 'slice "coins" lowers the valuable "coins"', 1, true) ~= nil, raised)
        expect.equal(tested.store.read(USER, profile.coins), { balance = 50 }, "nothing changed")

        local live = startInstance("live", nil)
        local liveProfile = declareProfile(live.store)
        live.store.loadAsync(USER)
        live.store.applyAll({
            live.store.edit(USER, liveProfile.coins, function(_: Coins): Coins?
                return { balance = 50 }
            end),
        })
        local function spendByEdit(): KuraTypes.StepsResult
            return live.store.applyAll({
                live.store.edit(USER, liveProfile.coins, function(data: Coins): Coins?
                    return { balance = data.balance - 20 }
                end),
            })
        end
        expect.equal(reasonOf(spendByEdit()), "ok", "applied in production")
        expect.equal(live.world.counts["update.loweredTotal"], 1, "and counted")
        live.world.failNext("UpdateAsync", KEY, "before")
        live.store.saveAsync(USER)
        expect.equal(live.store.canMoveValue(USER), false)
        expect.equal(reasonOf(spendByEdit()), "NotConfirmed", "value leaves only when it may move")
        expect.equal(live.store.read(USER, liveProfile.coins), { balance = 30 }, "nothing changed")
    end)

    spec.test("a unique item that update steps move between slices has not left the record", function(expect)
        local started = startInstance("test", nil)
        local store = started.store
        local profile = declareProfile(store)
        store.loadAsync(USER)
        store.applyAll({
            store.edit(USER, profile.inventory, function(data: Bag): Bag?
                return withItem(data, "sword-1", true)
            end),
        })
        local moved = store.applyAll({
            store.edit(USER, profile.inventory, function(data: Bag): Bag?
                return withItem(data, "sword-1", false)
            end),
            store.edit(USER, profile.bank, function(data: Bag): Bag?
                return withItem(data, "sword-1", true)
            end),
        })
        expect.equal(reasonOf(moved), "ok", "a move inside the record lowers nothing")
        local dropped = expect.fails(function()
            store.applyAll({
                store.edit(USER, profile.bank, function(data: Bag): Bag?
                    return withItem(data, "sword-1", false)
                end),
            })
        end)
        expect.truthy(string.find(dropped, 'lowers the unique item "sword-1"', 1, true) ~= nil, dropped)
    end)

    spec.test("an update step asks the allow hooks with no operation, and keeps the freeze", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local store = game.store
        local asked: { KuraTypes.Request } = {}
        local refusing = true
        store.allow(function(request: KuraTypes.Request): KuraTypes.AllowReason?
            table.insert(asked, request)
            return if refusing then "Limited" else nil
        end)
        store.loadAsync(USER)
        local function grant(): KuraTypes.StepsResult
            return store.applyAll({
                store.edit(USER, game.coins, function(data: Coins): Coins?
                    return { balance = data.balance + 3 }
                end),
            })
        end
        expect.equal(reasonOf(grant()), "Limited")
        expect.equal(game.balance(USER), 0, "nothing changed")
        expect.equal(asked[1], {
            id = USER,
            record = "player/u1234567890",
            slice = "coins",
            origin = "game",
            mandatory = false,
        }, "asked as a plain update")
        refusing = false
        expect.equal(reasonOf(grant()), "ok")
        local held = store.read(USER, game.coins)
        local changedInPlace = pcall(function()
            if held ~= nil then
                held.balance = 99
            end
        end)
        expect.equal(changedInPlace, false, "the value an update step leaves is frozen")
    end)

    spec.test("the replay check replays update steps", function(expect)
        local started = startInstance("test", nil)
        local store = started.store
        local profile = declareProfile(store)
        local bonus = 1
        store.loadAsync(USER)
        expect.equal(
            reasonOf(store.applyAll({
                store.edit(USER, profile.coins, function(data: Coins): Coins?
                    return { balance = data.balance + bonus }
                end),
            })),
            "ok"
        )
        expect.equal(started.world.failures, {}, "the double run sees nothing")
        bonus = 2
        store.saveAsync(USER)
        local failures = started.world.failures
        expect.equal(#failures, 1, "the edit read outside state that changed before the save")
        local message = failures[1] or ""
        expect.truthy(string.find(message, 'an update on slice "coins"', 1, true) ~= nil, message)
    end)
end
