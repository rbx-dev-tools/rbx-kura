-- What a forgotten clone does in option A, with and without the freeze. The operation spends coins
-- but changes the value it was given instead of a copy.
local ImmutTypes = require("../ImmutTypes")
local SpecTypes = require("../../spec/SpecTypes")
local deepFreeze = require("../../../src/libraries/deepFreeze")

type Wallet = { coins: ImmutTypes.Coins, history: { number } }

local function forgetfulSpend(data: Wallet, amount: number): Wallet
    local new = table.clone(data)
    new.coins.balance -= amount -- forgot to clone `coins`: this writes into the old value
    return new
end

local function total(data: Wallet): number
    return data.coins.balance
end

return function(spec: SpecTypes.Spec)
    spec.test("frozen values: a forgotten clone raises at once, and nothing changes", function(expect)
        local old: Wallet = { coins = { balance = 100 }, history = {} }
        deepFreeze(old)
        local problem = expect.fails(function()
            forgetfulSpend(old, 30)
        end)
        expect.truthy(string.find(problem, "readonly", 1, true) ~= nil, problem)
        expect.equal(old.coins.balance, 100, "old balance")
    end)

    spec.test("unfrozen values: the old value changes and the totals see no move of value", function(expect)
        local old: Wallet = { coins = { balance = 100 }, history = {} }
        local before = total(old)
        local new = forgetfulSpend(old, 30)
        -- runOperation measures the totals of `old` after the run: the old value was changed in
        -- place, so before and after agree and the 30 coins leave unseen.
        expect.equal(total(old), 70, "the old value was changed")
        expect.equal(total(new) - total(old), 0, "the measured difference")
        expect.equal(before - total(new), 30, "what really left")
    end)
end
