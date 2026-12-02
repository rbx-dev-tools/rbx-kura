-- The valuables of a slice (requirements A3, A4, I1, design 35.4): a function gives an amount or a
-- set of ids on the default, and that kind never changes, between calls or between slices; a name
-- adds up across slices in what `applied` reports; an id held by two valuables of a slice, or a
-- change of kind, refuses the change with nothing kept.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

type Wallet = { coins: number }
type Bag = { swords: { [string]: boolean }, shields: { [string]: boolean } }

local USER = 1234567890

local function newStore(): KuraTypes.Store
    return createStore({ services = createMemoryWorld().server("job-a"), storeName = "spec" })
end

-- The message of the failure a refused call carries, or "".
local function messageOf<R, T>(result: KuraTypes.ApplyResult<R, T>): string
    local failure = if result.ok then nil else asTable(result.detail)
    local message = if failure ~= nil then failure.message else nil
    return if type(message) == "string" then message else ""
end

local function failsWith(expect: SpecTypes.Expect, text: string, declare: () -> ())
    local message = expect.fails(declare, text)
    expect.truthy(string.find(message, text, 1, true) ~= nil, message)
end

return function(spec: SpecTypes.Spec)
    spec.test("a valuable has a text name and gives an amount or a set of ids on the default", function(expect)
        local store = newStore()
        failsWith(expect, "needs a name", function()
            store.slice<<Wallet>>({
                key = "a",
                default = { coins = 0 },
                valuables = {
                    [""] = function(data)
                        return data.coins
                    end,
                },
            })
        end)
        local notFunction: { [string]: unknown } = { key = "b", default = { coins = 0 }, valuables = { coins = 3 } }
        failsWith(expect, "must be a function", function()
            store.slice((notFunction :: unknown) :: any) -- any: a definition its type refuses
        end)
        failsWith(expect, "neither an amount", function()
            store.slice<<Wallet>>({
                key = "c",
                default = { coins = 0 },
                valuables = {
                    coins = function(_)
                        return 0 / 0
                    end,
                },
            })
        end)
        local text: { [string]: unknown } = {
            key = "d",
            default = { coins = 0 },
            valuables = {
                coins = function(): string
                    return "lots"
                end,
            },
        }
        failsWith(expect, "neither an amount", function()
            store.slice((text :: unknown) :: any) -- any: a definition its type refuses
        end)
        failsWith(expect, "could not be checked: its code raised", function()
            store.slice<<Wallet>>({
                key = "e",
                default = { coins = 0 },
                valuables = {
                    coins = function(_): number
                        error("broken")
                    end,
                },
            })
        end)
        local wallet = store.slice<<Wallet>>({
            key = "wallet",
            default = { coins = 0 },
            valuables = {
                coins = function(data)
                    return data.coins
                end,
            },
        })
        expect.equal(wallet.key, "wallet")
    end)

    spec.test("a name keeps one kind across slices", function(expect)
        local store = newStore()
        store.slice<<Wallet>>({
            key = "wallet",
            default = { coins = 0 },
            valuables = {
                coins = function(data)
                    return data.coins
                end,
            },
        })
        failsWith(expect, "a name adds up across slices, so it keeps one kind", function()
            store.slice<<Bag>>({
                key = "bag",
                default = { swords = {}, shields = {} },
                valuables = {
                    coins = function(data)
                        return data.swords
                    end,
                },
            })
        end)
    end)

    spec.test("a valuable that changes kind, or an id held twice, refuses the change", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("job-a"), storeName = "spec" })
        local wallet = store.slice<<Wallet>>({
            key = "wallet",
            default = { coins = 0 },
            valuables = {
                coins = function(data)
                    if data.coins > 10 then
                        return {}
                    end
                    return data.coins
                end,
            },
        })
        local bag = store.slice<<Bag>>({
            key = "bag",
            default = { swords = {}, shields = {} },
            valuables = {
                swords = function(data)
                    return data.swords
                end,
                shields = function(data)
                    return data.shields
                end,
            },
        })
        local earn = wallet.operation({
            name = "Wallet.earn",
            run = function(data, amount: number)
                return { coins = data.coins + amount }, nil
            end,
        })
        local forge = bag.operation({
            name = "Bag.forge",
            run = function(data, id: string)
                local swords, shields = table.clone(data.swords), table.clone(data.shields)
                swords[id], shields[id] = true, true
                return { swords = swords, shields = shields }, nil
            end,
        })
        expect.truthy(store.loadAsync(USER).ok, "loaded")
        expect.truthy(store.apply(USER, earn, 5).ok, "an amount that stays an amount")
        local changed = store.apply(USER, earn, 20)
        expect.equal(changed.ok, false, "the valuable gave a set of ids")
        expect.truthy(string.find(messageOf(changed), "never changes", 1, true), messageOf(changed))
        expect.equal(store.read(USER, wallet), { coins = 5 }, "nothing kept")
        local twice = store.apply(USER, forge, "sword-1")
        expect.equal(twice.ok, false, "one id under two names of the slice")
        expect.truthy(string.find(messageOf(twice), "held twice", 1, true), messageOf(twice))
        expect.equal(store.read(USER, bag), { swords = {}, shields = {} }, "nothing kept")
    end)

    spec.test("`applied` reports each valuable by its name, which adds up across slices", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("job-a"), storeName = "spec" })
        local function coinsOf(data: Wallet): number
            return data.coins
        end
        local wallet =
            store.slice<<Wallet>>({ key = "wallet", default = { coins = 0 }, valuables = { coins = coinsOf } })
        local bank = store.slice<<Wallet>>({ key = "bank", default = { coins = 0 }, valuables = { coins = coinsOf } })
        local bag = store.slice<<Bag>>({
            key = "bag",
            default = { swords = {}, shields = {} },
            valuables = {
                swords = function(data)
                    return data.swords
                end,
            },
        })
        local earn = wallet.operation({
            name = "Wallet.earn",
            run = function(data, amount: number)
                return { coins = data.coins + amount }, nil
            end,
        })
        local deposit = bank.operation({
            name = "Bank.deposit",
            run = function(data, amount: number)
                return { coins = data.coins + amount }, nil
            end,
        })
        local spend = wallet.operation({
            name = "Wallet.spend",
            run = function(data, amount: number)
                return { coins = data.coins - amount }, nil
            end,
        })
        local mint = bag.operation({
            name = "Bag.mint",
            run = function(data, id: string)
                local swords = table.clone(data.swords)
                swords[id] = true
                return { swords = swords, shields = data.shields }, nil
            end,
        })
        local events: { KuraTypes.Applied } = {}
        store.signals.applied.connect(function(event)
            table.insert(events, event)
        end)
        expect.truthy(store.loadAsync(USER).ok, "loaded")
        expect.truthy(store.apply(USER, earn, 30).ok, "earned")
        expect.truthy(store.apply(USER, mint, "sword-1").ok, "minted")
        local moved = store.applyAll({ store.step(USER, spend, 10), store.step(USER, deposit, 10) })
        expect.truthy(moved.ok, "the coins went from the wallet to the bank")
        expect.equal(events[1].deltas, { coins = 30 })
        expect.equal(events[1].balances, { coins = 30 })
        expect.equal(events[2].uniquesIn, { swords = { "sword-1" } })
        expect.equal(events[2].uniquesOut, {})
        expect.equal(events[3].deltas, { coins = -10 })
        expect.equal(events[4].deltas, { coins = 10 })
        expect.equal(world.failures, {})
    end)
end
