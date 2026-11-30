-- The public API, used the way a game uses it (requirement A7). This file has no cast and no
-- `any`: that it passes the strict analysis under both type solvers is the first thing it tests.
-- Run, it also checks that each call answers what its type says, on the simulated services.
local PlayerData = require("../src")
local SpecTypes = require("../bench/spec/SpecTypes")
local createMemoryWorld = require("./testing/createMemoryWorld")

type Coins = { balance: number }
type Item = { kind: string, madeBy: string }
type Inventory = { items: { [string]: Item } }
type Settings = { music: boolean, language: string }
type NewItem = { id: string, kind: string }

local USER_ID = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a game declares its slices and operations and uses them with no cast", function(expect)
        local world = createMemoryWorld()
        local playerData = PlayerData.createPlayerData(world.server("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20"), {
            game = "mygame",
            dataVersion = 1,
            environment = "test",
            freezeValues = true,
            strictUpdates = true,
        })

        -- A feature declares its slice: a key and a default are enough.
        local noCoins: Coins = { balance = 0 }
        local coinsSlice = playerData.slice({
            key = "coins",
            default = noCoins,
            totals = {
                coins = function(data: Coins): number
                    return data.balance
                end,
            },
        })
        local noItems: Inventory = { items = {} }
        local inventorySlice = playerData.slice({
            key = "inventory",
            default = noItems,
            uniques = function(data: Inventory): { [string]: boolean }
                local held: { [string]: boolean } = {}
                for id in data.items do
                    held[id] = true
                end
                return held
            end,
        })
        local firstSettings: Settings = { music = true, language = "en" }
        local settingsSlice = playerData.slice({ key = "settings", default = firstSettings })

        -- And its operations: pure functions of the data and of their arguments.
        local earnCoins = playerData.operation({
            name = "Coins.earn",
            slice = coinsSlice,
            category = "Gameplay",
            run = function(data: Coins, amount: number): (Coins?, number)
                local balance = data.balance + amount
                return { balance = balance }, balance
            end,
        })
        local spendCoins = playerData.operation({
            name = "Coins.spend",
            slice = coinsSlice,
            category = "Shop",
            run = function(data: Coins, amount: number): (Coins?, number)
                if data.balance < amount then
                    return nil, data.balance
                end
                return { balance = data.balance - amount }, data.balance - amount
            end,
        })
        local addItem = playerData.operation({
            name = "Inventory.add",
            slice = inventorySlice,
            run = function(data: Inventory, item: NewItem): (Inventory?, boolean)
                if data.items[item.id] ~= nil then
                    return nil, false
                end
                local items = table.clone(data.items)
                items[item.id] = { kind = item.kind, madeBy = "Shop.buy" }
                return { items = items }, true
            end,
        })

        -- Systems bind to sessions and listen to a slice.
        local bound: { PlayerData.Id } = {}
        local unbound = 0
        local stopObserving = playerData.observe(function(id: PlayerData.Id): PlayerData.Cleanup?
            table.insert(bound, id)
            return function()
                unbound += 1
            end
        end)
        local seen: { number } = {}
        local operations: { string } = {}
        local stopListening = playerData.changed(coinsSlice, function(_, new: Coins, old: Coins, operation: string?)
            table.insert(seen, new.balance - old.balance)
            table.insert(operations, operation or "update")
        end)
        local saves: { PlayerData.SaveOutcome } = {}
        playerData.signals.saved.connect(function(_, outcome: PlayerData.SaveOutcome, _)
            table.insert(saves, outcome)
        end)

        expect.equal(playerData.read(USER_ID, coinsSlice), nil, "nothing is read before the load")
        local loaded = playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok, "the load of a new player")
        expect.equal(#bound, 1, "the session was bound")
        expect.truthy(playerData.exitsOpen(USER_ID), "value may leave a session just acquired")

        local earned = playerData.apply(USER_ID, earnCoins, 25)
        if earned.ok then
            local balance: number = earned.value
            expect.equal(balance, 25)
        else
            error(`earning was refused: {earned.reason}`)
        end
        local coins = playerData.read(USER_ID, coinsSlice)
        if coins ~= nil then
            local balance: number = coins.balance
            expect.equal(balance, 25)
        end

        local tooDear = playerData.apply(USER_ID, spendCoins, 100)
        if tooDear.ok then
            error("spending more than the balance was accepted")
        else
            expect.equal(tooDear.reason, "Refused")
            expect.equal(tooDear.detail, 25, "the result of the operation says why")
        end

        -- A purchase touches two slices: synchronous, all or nothing.
        local sword: NewItem = { id = "sword-00f3", kind = "sword" }
        local bought = playerData.applyAll({
            playerData.step(USER_ID, spendCoins, 10),
            playerData.step(USER_ID, addItem, sword),
        })
        expect.truthy(bought.ok, "the purchase")
        local again = playerData.applyAll({
            playerData.step(USER_ID, spendCoins, 10),
            playerData.step(USER_ID, addItem, sword),
        })
        expect.equal(again.ok, false, "the same item twice is refused")
        local after = playerData.read(USER_ID, coinsSlice)
        expect.equal(if after then after.balance else nil, 15, "and its coins were not taken")
        local inventory = playerData.read(USER_ID, inventorySlice)
        if inventory ~= nil then
            local kind: string = inventory.items[sword.id].kind
            expect.equal(kind, "sword")
        end

        -- A plain update, for what is not value.
        local quiet = playerData.update(USER_ID, settingsSlice, function(data: Settings): Settings?
            return { music = false, language = data.language }
        end)
        if quiet.ok then
            local music: boolean = quiet.value.music
            expect.equal(music, false)
        end
        expect.fails(function()
            playerData.update(USER_ID, coinsSlice, function(data: Coins): Coins?
                return { balance = data.balance - 1 }
            end)
        end, "an update that lowers a total")

        expect.equal(seen, { 25, -10 }, "changed fired once per write, with the old value")
        expect.equal(operations, { "Coins.earn", "Coins.spend" })

        local outcome: PlayerData.SaveOutcome = playerData.saveAsync(USER_ID)
        expect.equal(outcome, "Saved")
        if loaded.ok then
            local session: PlayerData.Session = loaded.value
            expect.equal(playerData.releaseAsync(session), "Saved")
            expect.equal(playerData.releaseAsync(session), "NotOwned", "a session is released once")
        end
        expect.equal(saves, { "Saved", "Saved" })
        expect.equal(unbound, 1, "the cleanup of the binding ran")
        expect.equal(playerData.read(USER_ID, coinsSlice), nil, "nothing is read after the release")
        local late = playerData.apply(USER_ID, earnCoins, 1)
        expect.equal(if late.ok then "ok" else late.reason, "NotLoaded")

        stopObserving()
        stopListening()
        expect.equal(world.failures, {}, "no listener threw")
    end)
end
