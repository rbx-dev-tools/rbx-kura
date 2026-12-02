-- The public API, used the way a game uses it (requirement A7). This file has no cast and no
-- `any`: that it passes the strict analysis under both type solvers is the first thing it tests.
-- Run, it also checks that each call answers what its type says, on the simulated services.
local Kura = require("../src")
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
        local store = Kura.createStore({
            services = world.server("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20"),
            storeName = "mygame",
            freezeValues = true,
            strictUpdates = true,
        })

        -- A feature declares its slice: a key and a default are enough. What a player can buy,
        -- trade or lose goes in `valuables`, typed with no annotation once the call names its type.
        local coinsSlice = store.slice<<Coins>>({
            key = "coins",
            default = { balance = 0 },
            valuables = {
                coins = function(data)
                    return data.balance
                end,
            },
        })
        local inventorySlice = store.slice<<Inventory>>({
            key = "inventory",
            default = { items = {} },
            valuables = {
                items = function(data)
                    local held: { [string]: boolean } = {}
                    for id in data.items do
                        held[id] = true
                    end
                    return held
                end,
            },
        })
        local firstSettings: Settings = { music = true, language = "en" }
        local settingsSlice = store.slice({ key = "settings", default = firstSettings })

        -- And its operations: pure functions of the data and of their arguments. The arguments are
        -- annotated, since nothing else says what they are, and so are the results of an operation
        -- that can refuse: LuauSolverV2 types them from the first `return` (design 9.4).
        local earnCoins = coinsSlice.operation({
            name = "Coins.earn",
            category = "Gameplay",
            run = function(data, amount: number)
                local balance = data.balance + amount
                return { balance = balance }, balance
            end,
        })
        local spendCoins = coinsSlice.operation({
            name = "Coins.spend",
            category = "Shop",
            run = function(data, amount: number): (Coins?, number)
                if data.balance < amount then
                    return nil, data.balance
                end
                return { balance = data.balance - amount }, data.balance - amount
            end,
        })
        local addItem = inventorySlice.operation({
            name = "Inventory.add",
            run = function(data, item: NewItem): (Inventory?, boolean)
                if data.items[item.id] ~= nil then
                    return nil, false
                end
                local items = table.clone(data.items)
                items[item.id] = { kind = item.kind, madeBy = "Shop.buy" }
                return { items = items }, true
            end,
        })

        -- Systems bind to sessions and listen to a slice.
        local bound: { Kura.Id } = {}
        local unbound = 0
        local stopObserving = store.observe(function(id: Kura.Id): Kura.Cleanup?
            table.insert(bound, id)
            return function()
                unbound += 1
            end
        end)
        local seen: { number } = {}
        local operations: { string } = {}
        local stopListening = coinsSlice.changed(function(_, new, old, operation)
            table.insert(seen, new.balance - old.balance)
            table.insert(operations, operation or "update")
        end)
        local saves: { Kura.SaveOutcome } = {}
        store.signals.saved.connect(function(_, outcome: Kura.SaveOutcome, _)
            table.insert(saves, outcome)
        end)

        expect.equal(store.read(USER_ID, coinsSlice), nil, "nothing is read before the load")
        local loaded = store.loadAsync(USER_ID)
        expect.truthy(loaded.ok, "the load of a new player")
        expect.equal(#bound, 1, "the session was bound")
        expect.truthy(store.canMoveValue(USER_ID), "value may leave a session just acquired")

        local earned = store.apply(USER_ID, earnCoins, 25)
        if earned.ok then
            local balance: number = earned.value
            expect.equal(balance, 25)
        else
            error(`earning was refused: {earned.reason}`)
        end
        local coins = store.read(USER_ID, coinsSlice)
        if coins ~= nil then
            local balance: number = coins.balance
            expect.equal(balance, 25)
        end

        local tooDear = store.apply(USER_ID, spendCoins, 100)
        if tooDear.ok then
            error("spending more than the balance was accepted")
        else
            expect.equal(tooDear.reason, "Refused")
            expect.equal(tooDear.detail, 25, "the result of the operation says why")
        end

        -- A purchase touches two slices: synchronous, all or nothing.
        local sword: NewItem = { id = "sword-00f3", kind = "sword" }
        local bought = store.applyAll({
            store.step(USER_ID, spendCoins, 10),
            store.step(USER_ID, addItem, sword),
        })
        expect.truthy(bought.ok, "the purchase")
        local again = store.applyAll({
            store.step(USER_ID, spendCoins, 10),
            store.step(USER_ID, addItem, sword),
        })
        expect.equal(again.ok, false, "the same item twice is refused")
        local after = store.read(USER_ID, coinsSlice)
        expect.equal(if after then after.balance else nil, 15, "and its coins were not taken")
        local inventory = store.read(USER_ID, inventorySlice)
        if inventory ~= nil then
            local kind: string = inventory.items[sword.id].kind
            expect.equal(kind, "sword")
        end

        -- A plain update, for what is not value.
        local quiet = settingsSlice.update(USER_ID, function(data)
            return { music = false, language = data.language }
        end)
        if quiet.ok then
            local music: boolean = quiet.value.music
            expect.equal(music, false)
        end
        expect.fails(function()
            coinsSlice.update(USER_ID, function(data)
                return { balance = data.balance - 1 }
            end)
        end, "an update that lowers a total")

        expect.equal(seen, { 25, -10 }, "changed fired once per write, with the old value")
        expect.equal(operations, { "Coins.earn", "Coins.spend" })

        local outcome: Kura.SaveOutcome = store.saveAsync(USER_ID)
        expect.equal(outcome, "Saved")
        if loaded.ok then
            local session: Kura.Session = loaded.value
            expect.equal(store.releaseAsync(session), "Saved")
            expect.equal(store.releaseAsync(session), "NotOwned", "a session is released once")
        end
        expect.equal(saves, { "Saved", "Saved" })
        expect.equal(unbound, 1, "the cleanup of the binding ran")
        expect.equal(store.read(USER_ID, coinsSlice), nil, "nothing is read after the release")
        local late = store.apply(USER_ID, earnCoins, 1)
        expect.equal(if late.ok then "ok" else late.reason, "NotLoaded")

        stopObserving()
        stopListening()
        expect.equal(world.failures, {}, "no listener threw")
    end)
end
