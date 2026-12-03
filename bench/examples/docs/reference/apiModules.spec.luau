local SpecTypes = require("../../../spec/SpecTypes")
local apiModules = require("./apiModules")
local openStore = require("../openStore")

local USER = 1234567890
local FRIEND = 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("every module of the page turns on, and its call does what its comment says", function(expect)
        local opened = openStore()
        local store = opened.store
        local shown = apiModules(store, USER, FRIEND)
        local gift = shown.sent.awaitAsync()
        expect.equal(gift.ok, true, "the gift arrived")
        expect.equal(shown.sent.status(), "done")
        expect.equal(shown.ordered.ok, true, "the order is placed")
        local trade = shown.traded.awaitAsync()
        expect.equal(trade.ok, true, "the trade is applied")
        local mine = store.read(USER, shown.coins)
        local theirs = store.read(FRIEND, shown.coins)
        expect.equal(if theirs then theirs.balance else nil, 115, "100, the gift of 5 and the trade of 10")
        expect.equal(if mine then mine.balance else nil, 185, "100, minus 15, plus the order")
        expect.equal(opened.world.failures, {})
    end)
end
