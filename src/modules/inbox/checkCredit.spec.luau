local InboxTypes = require("./InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local checkCredit = require("./checkCredit")

local function entry(amounts: { [string]: number }, uniques: { string }?): InboxTypes.Delivery
    return {
        from = "player/u1234567890",
        to = "player/u2345678901",
        seq = 1,
        operation = "Coins.receiveGift",
        args = nil,
        amounts = amounts,
        uniques = uniques,
    }
end

local function applied(
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string }
): PlayerDataTypes.Moved
    return { ok = true, value = nil, deltas = deltas, uniquesIn = uniquesIn, uniquesOut = uniquesOut, balances = {} }
end

return function(spec: SpecTypes.Spec)
    spec.test("a credit that gives what the debit took matches", function(expect)
        expect.equal(checkCredit(entry({ coins = 50 }), applied({ coins = 50 }, {}, {})), nil)
        expect.equal(checkCredit(entry({}, { "sword-a" }), applied({}, { "sword-a" }, {})), nil)
        expect.equal(checkCredit(entry({}), applied({}, {}, {})), nil, "a message moves nothing")
    end)

    spec.test("a credit of another amount, or of another total, does not", function(expect)
        expect.truthy(checkCredit(entry({ coins = 50 }), applied({ coins = 60 }, {}, {})), "more")
        expect.truthy(checkCredit(entry({ coins = 50 }), applied({}, {}, {})), "nothing")
        expect.truthy(checkCredit(entry({ coins = 50 }), applied({ coins = 50, gems = 1 }, {}, {})), "another total")
        expect.truthy(checkCredit(entry({}), applied({ coins = -5 }, {}, {})), "a credit that takes")
    end)

    spec.test("the unique items that come in are those the debit took out", function(expect)
        expect.truthy(checkCredit(entry({}, { "sword-a" }), applied({}, {}, {})), "none came in")
        expect.truthy(checkCredit(entry({}, { "sword-a" }), applied({}, { "sword-b" }, {})), "another came in")
        expect.truthy(checkCredit(entry({}), applied({}, { "sword-a" }, {})), "one came from nowhere")
        expect.truthy(checkCredit(entry({}), applied({}, {}, { "sword-a" })), "a credit took one out")
    end)
end
